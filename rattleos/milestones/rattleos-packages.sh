#!/usr/bin/env bash
# RattleOS milestone 11 — proof-carrying executable package, DEVELOPMENT profile.
# No QEMU, root privileges, networking, or guest kernel changes.
set -euo pipefail
sandbox="${RATTLE_SANDBOX:-$HOME/src/rattle-sandbox}"
repo="${RATTLE_REPO:-$HOME/src/rattle}"
lab="${RATTLEOS_DIR:-$HOME/src/rattleos-lab}"
src="$sandbox/experiment/package11"
out="$sandbox/output/package11"
bwrap_bin="${BWRAP:-bwrap}"
fail() { echo "ERROR: $*" >&2; exit 1; }
case "${1:-}" in
    "") mode=build-test; package="$lab/packages/resource-reference.rpk";;
    --verify) [[ $# -eq 2 ]] || fail "Usage: $0 --verify FILE.rpk"; mode=verify; package="$2";;
    --inspect) [[ $# -eq 2 ]] || fail "Usage: $0 --inspect FILE.rpk"; mode=inspect; package="$2";;
    *) fail "Usage: $0 [--verify FILE.rpk | --inspect FILE.rpk]";;
esac
command -v python3 >/dev/null || fail "Missing python3."
if [[ "$mode" != inspect ]]; then
    for cmd in "$bwrap_bin" nice; do command -v "$cmd" >/dev/null || fail "Missing $cmd."; done
    [[ -d "$repo/rattle/build/call-table/src" ]] || fail "Missing Rattle repository."
fi
if [[ "$mode" == build-test ]]; then
    [[ -s "$sandbox/output/contracts/contracts.theorem" && -s "$sandbox/output/contracts/contracts-linux" ]] || fail "Run milestone 10B (rattleos-contracts.sh) first."
fi
mkdir -p "$src" "$out" "$lab/packages"
echo "===================================="
echo " RattleOS - Milestone 11"
echo " RPK-1 proof-carrying packages"
echo " Development profile | no execution"
echo "===================================="
cat > "$src/rpk.py" <<'RPK_SOURCE'
#!/usr/bin/env python3
"""RattleOS proof-carrying package v1, reference DEVELOPMENT profile."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import sys
import tempfile
from dataclasses import dataclass

MAGIC = b"RATTLEP1"
HEADER = struct.Struct("<8sI")
MAX_MANIFEST = 16 * 1024
MAX_SECTION = 2 * 1024 * 1024
MAX_PACKAGE = 8 * 1024 * 1024
TOOL_HASHES = {
    "rattle": "f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0",
    "antt": "d0c5009a2caf3a12c0257a93821281ee17e197efe77560d6b2658cbfbcccb6fe",
}
# This policy is supplied by the local verifier, NEVER by the package.
PINNED_INPUTS = {
    "standard": "64b791ba6b88774542171481724b60a6a4229355794ebdddd584645bf9bfae69",
    "source": "1bbcfbbdc71de97a8a1ec35f84b49d058e8b61523ee95a0659a9893a83e7f99b",
    "proof": "4210b0f32103e29021ac2d9934ca60cda10077c34b9a90fd8e544ba721caaa56",
    "schema-project": "6fe13adfbca4ccba1fbd14457bbef133cf103973f4e778078d76a1f078dcc8cd",
    "schema": "38db49fffc88ef3f4f6b9c37ffc90e2d0f89b1705ef84c12970efdae708f0a7c",
    "logic-args": "491338c86cd94e6d0281df77dcde5a178142684b1954b6b163bc8a1470a5023c",
    "logic-hashes": "7687711a4d6877d1e9086934145c6e92cda9b10fcd5c7fcdbdb13c5b9ca1f985",
}
NAMES = tuple(PINNED_INPUTS) + ("theorem", "executable")
META = {
    "format": "RPK-1",
    "version": 1,
    "profile": "rcs1-resource-reference-linux-v1",
    "admission": "development-only",
    "contract_standard": "RCS-1/0.1",
    "crate": "rcscore",
    "entry": "main",
    "target": {"architecture": "x86_64", "abi": "linux-sysv", "object": "static-pie-elf64"},
    "model": {"name": "rattle-linux", "identity_section": "logic-hashes",
              "rcs_evidence": "abstract-example-only"},
    "toolchain": TOOL_HASHES,
    "dependencies": [],
    "runtime": {"compiler_fuel": 0, "stack_bytes": 1048576, "table_bytes": 1048576},
    "coverage": "resource-charge-status-and-transition; not full-rcs1-machine-evidence",
}
HEX = re.compile(r"[0-9a-f]{64}\Z")


class Reject(Exception):
    pass


def require(ok, reason):
    if not ok:
        raise Reject(reason)


def digest(blob):
    return hashlib.sha256(blob).hexdigest()


def canonical(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=True,
                      allow_nan=False).encode("ascii")


def unique_keys(pairs):
    obj = {}
    for key, val in pairs:
        require(key not in obj, "duplicate JSON key")
        obj[key] = val
    return obj


def reject_constant(x):
    raise Reject("unsupported JSON constant")


def bounded_read(path, maximum):
    with Path(path).open("rb") as f:
        data = f.read(maximum + 1)
    require(0 < len(data) <= maximum, "empty or oversized file: " + str(path))
    return data


@dataclass
class Package:
    raw: bytes
    manifest: dict
    sections: dict

    @property
    def id(self):
        return digest(self.raw)


def pack(sections, override=None):
    """Only writes fixed ordered sections; verifier is independent of claims here."""
    require(tuple(sections) == NAMES, "incorrect section order")
    records = [{"name": n, "size": len(sections[n]), "sha256": digest(sections[n])}
               for n in NAMES]
    manifest = {**META, "sections": records}
    if override:
        manifest.update(override)
    data = canonical(manifest)
    require(len(data) <= MAX_MANIFEST, "manifest too large")
    return HEADER.pack(MAGIC, len(data)) + data + b"".join(sections[n] for n in NAMES)


def parse(raw):
    require(HEADER.size <= len(raw) <= MAX_PACKAGE, "package size invalid")
    magic, length = HEADER.unpack_from(raw)
    require(magic == MAGIC, "bad package magic/version")
    require(0 < length <= MAX_MANIFEST, "manifest length invalid")
    off = HEADER.size + length
    require(off <= len(raw), "truncated manifest")
    manifest_bytes = raw[HEADER.size:off]
    try:
        manifest = json.loads(manifest_bytes.decode("ascii"), object_pairs_hook=unique_keys,
                              parse_constant=reject_constant)
        require(type(manifest) is dict, "manifest must be an object")
        require(canonical(manifest) == manifest_bytes, "noncanonical manifest")
    except (UnicodeError, ValueError, TypeError, RecursionError) as ex:
        raise Reject("invalid manifest JSON") from ex
    require(set(manifest) == set(META) | {"sections"}, "unexpected/missing metadata")
    actual = {k: manifest[k] for k in META}
    require(canonical(actual) == canonical(META), "unsupported or altered verifier profile metadata")
    records = manifest["sections"]
    require(type(records) is list and len(records) == len(NAMES), "missing/extra sections")
    sections = {}
    for expected, rec in zip(NAMES, records):
        require(type(rec) is dict and set(rec) == {"name", "size", "sha256"}, "invalid section record")
        require(rec["name"] == expected, "unexpected or duplicate section name/order")
        size, sha = rec["size"], rec["sha256"]
        require(type(size) is int and 0 < size <= MAX_SECTION, "section size invalid")
        require(type(sha) is str and HEX.fullmatch(sha), "section digest invalid")
        require(size <= len(raw) - off, "truncated section")
        content = raw[off:off + size]
        require(digest(content) == sha, "section hash mismatch: " + expected)
        sections[expected] = content
        off += size
    require(off == len(raw), "trailing/undeclared data")
    for name, expected in PINNED_INPUTS.items():
        require(digest(sections[name]) == expected, "reference policy does not authorize " + name)
    require(sections["executable"][:6] == b"\x7fELF\x02\x01", "not an ELF64 little-endian executable")
    return Package(raw, manifest, sections)


def build(sandbox):
    src = sandbox / "experiment" / "contracts"
    out = sandbox / "output" / "contracts"
    paths = {
        "standard": src / "RCS-1.md",
        "source": src / "main.rt",
        "proof": src / "Lib.antt",
        "schema-project": src / "schema/antt-project.json",
        "schema": src / "schema/src/Lib.antt",
        "logic-args": out / "logic.args",
        "logic-hashes": out / "logic.hashes",
        "theorem": out / "contracts.theorem",
        "executable": out / "contracts-linux",
    }
    return parse(pack({name: bounded_read(paths[name], MAX_SECTION) for name in NAMES}))


@dataclass(frozen=True)
class Replay:
    # Bound to the exact replay input bytes in this verifier process.
    input_hashes: tuple
    theorem: bytes
    executable: bytes


def inputs(p):
    return tuple((name, digest(p.sections[name])) for name in PINNED_INPUTS)


def replay(package, tools, repo, bwrap):
    for name, expected in TOOL_HASHES.items():
        path = tools / name
        require(digest(bounded_read(path, 256 * 1024 * 1024)) == expected,
                "unapproved installed tool: " + name)
    require((repo / "antt/lib").is_dir(), "missing logic checkout")
    # No supplied theorem or ELF is passed to any executable, compiler or parser.
    # No supplied names are used as paths. The compiler sees only known pinned inputs.
    with tempfile.TemporaryDirectory(prefix="rpk-replay-") as tmp:
        work = Path(tmp)
        src, out = work / "src", work / "out"
        src.mkdir()
        out.mkdir()
        fixed = {
            "standard": src / "RCS-1.md",
            "source": src / "main.rt",
            "proof": src / "Lib.antt",
            "schema-project": src / "schema/antt-project.json",
            "schema": src / "schema/src/Lib.antt",
            "logic-args": out / "logic.args",
            "logic-hashes": out / "logic.hashes",
        }
        for name, path in fixed.items():
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(package.sections[name])
        cmd = ["nice", "-n", "10", bwrap, "--unshare-all", "--die-with-parent",
               "--new-session", "--clearenv", "--cap-drop", "ALL",
               "--ro-bind", str(tools), "/tool", "--ro-bind", str(src), "/probe",
               "--ro-bind", str(repo), "/src", "--bind", str(out), "/out",
               "--proc", "/proc", "--dev", "/dev", "--tmpfs", "/tmp",
               "--setenv", "HOME", "/tmp", "--chdir", "/tmp", "--"]

        def run(label, args):
            print(label, flush=True)
            result = subprocess.run(cmd + args, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, timeout=900)
            output = result.stdout.decode("utf-8", errors="replace")
            if output:
                print(output, end="" if output.endswith("\n") else "\n", flush=True)
            require(result.returncode == 0, "independent checker rejected: " + label)
            return output

        output = run("Checking formal contract schema independently...",
                     ["/tool/antt", "check", "--no-cache", "/probe/schema/src"])
        require("23 declaration(s) admitted, 0 rejected, 0 with holes" in output,
                "schema proof check incomplete")
        logic = [v for line in package.sections["logic-args"].decode("ascii").splitlines()
                 for v in ("--logic", line)]
        common = ["--threads", "2", "--crate-name", "rcscore",
                  "--logic-hashes", "/out/logic.hashes", *logic]
        run("Re-proving the packaged source (fresh theorem)...",
            ["/tool/rattle", "theorem", *common, "--output", "/out/contracts.theorem",
             "--antt", "Lib.antt=/probe/Lib.antt", "/probe/main.rt"])
        fresh_theorem = bounded_read(out / "contracts.theorem", MAX_SECTION)
        require(fresh_theorem == package.sections["theorem"],
                "supplied theorem differs from independently checked theorem")
        run("Generating executable from the independently checked theorem...",
            ["/tool/rattle", "verdict", "--fuel", "0", *common,
             "--output", "/out/contracts-linux", "--table-space", "1048576",
             "--stack-size", "1048576", "/out/contracts.theorem"])
        fresh_elf = bounded_read(out / "contracts-linux", MAX_SECTION)
        return Replay(inputs(package), fresh_theorem, fresh_elf)


def compare(package, fresh):
    require(inputs(package) == fresh.input_hashes, "replay input identity mismatch")
    require(package.sections["theorem"] == fresh.theorem, "theorem does not match independent replay")
    require(package.sections["executable"] == fresh.executable,
            "executable does not match independently compiled verdict")


def describe(p, verification):
    print("Package SHA-256:", p.id)
    print("Format/profile:", META["format"], META["profile"])
    print("Package size:", len(p.raw), "bytes;", len(NAMES), "sections")
    print("Target:", META["target"]["architecture"], META["target"]["abi"])
    print("Theorem SHA-256:", digest(p.sections["theorem"]))
    print("Executable SHA-256:", digest(p.sections["executable"]))
    print("Result:", verification)
    print("Trusted-mode admission: NOT AUTHORIZED (development-only profile)")


def changed(blob, pos=-1):
    pos %= len(blob)
    return blob[:pos] + bytes([blob[pos] ^ 1]) + blob[pos+1:]


def selftests(p, fresh, sandbox):
    count = 0

    def rejected(label, raw, reason):
        nonlocal count
        try:
            other = parse(raw)
            # Same fresh independently generated pair, only if all replay inputs
            # are identical. This cache is internal to this run, never supplied.
            compare(other, fresh)
        except Reject as e:
            require(reason in str(e), f"{label}: rejected for wrong reason: {e}")
            count += 1
            print(f"[PASS] Rejected {label}: {e}")
            return
        raise Reject("negative case incorrectly accepted: " + label)

    def with_section(name, data):
        s = dict(p.sections)
        s[name] = data
        return pack(s)

    # Structure and raw digest attacks.
    rejected("ordinary ELF without package", p.sections["executable"], "magic")
    rejected("bad magic", changed(p.raw, 0), "magic")
    rejected("truncation", p.raw[:-1], "truncated")
    rejected("trailing data", p.raw + b"x", "trailing")
    rejected("raw executable tampering", changed(p.raw), "section hash mismatch")
    rejected("oversized manifest length", HEADER.pack(MAGIC, MAX_MANIFEST+1) + p.raw[HEADER.size:],
             "manifest length")
    off = HEADER.size + HEADER.unpack_from(p.raw)[1]
    manifest = dict(p.manifest)
    records = list(manifest["sections"])
    def reframe(m):
        b = canonical(m)
        return HEADER.pack(MAGIC, len(b)) + b + p.raw[off:]
    rejected("missing proof section", reframe({**manifest, "sections": [r for r in records if r["name"] != "proof"]}),
             "missing/extra sections")
    duplicate = [*records]
    duplicate[2] = records[1]
    rejected("duplicate section", reframe({**manifest, "sections": duplicate}), "duplicate section")
    invalid_size = [*records]
    invalid_size[0] = {**records[0], "size": True}
    rejected("boolean section length", reframe({**manifest, "sections": invalid_size}), "section size")
    raw_json = p.raw[HEADER.size:off]
    dup = b'{"format":"RPK-1",' + raw_json[1:]
    rejected("duplicate manifest key", HEADER.pack(MAGIC,len(dup))+dup+p.raw[off:], "duplicate JSON key")
    noncanonical = b" " + raw_json
    rejected("noncanonical manifest", HEADER.pack(MAGIC,len(noncanonical))+noncanonical+p.raw[off:], "noncanonical")
    # Policy attacks with recomputed hashes.
    for name in PINNED_INPUTS:
        rejected("rehash of altered " + name, with_section(name, changed(p.sections[name])),
                 "does not authorize " + name)
    rejected("altered resource declarations", pack(p.sections, {"runtime": {**META["runtime"], "stack_bytes": 2097152}}),
             "profile metadata")
    rejected("unsupported target", pack(p.sections, {"target": {**META["target"], "abi": "bare-metal"}}),
             "profile metadata")
    rejected("undeclared dependency", pack(p.sections, {"dependencies": ["unproved-library"]}),
             "profile metadata")
    rejected("different compiler identity", pack(p.sections, {"toolchain": {**TOOL_HASHES, "rattle": "0"*64}}),
             "profile metadata")
    rejected("self-asserted trusted admission", pack(p.sections, {"admission": "trusted"}),
             "profile metadata")
    # Same authorized replay inputs, entirely self-consistent hashes, false outputs.
    rejected("forged theorem with refreshed hashes", with_section("theorem", changed(p.sections["theorem"])),
             "theorem does not match")
    rejected("modified ELF with refreshed hashes", with_section("executable", changed(p.sections["executable"])),
             "executable does not match")
    unproved = bounded_read(sandbox/"output/contracts/native-test", MAX_SECTION)
    rejected("different, unverified ELF with refreshed hashes", with_section("executable", unproved),
             "executable does not match")
    return count


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("mode", choices=["build-test", "verify", "inspect"])
    cli.add_argument("package", type=Path)
    cli.add_argument("--sandbox", type=Path, required=True)
    cli.add_argument("--repo", type=Path, required=True)
    cli.add_argument("--bwrap", default="bwrap")
    a = cli.parse_args()
    sandbox, repo = a.sandbox.resolve(), a.repo.resolve()
    tools = sandbox/"rattle-x86_64-unknown-linux-musl"
    try:
        if a.mode == "build-test":
            package = build(sandbox)
        else:
            package = parse(bounded_read(a.package, MAX_PACKAGE))
        if a.mode == "inspect":
            describe(package, "structure and reference policy checked; proof NOT replayed")
            return
        print("[PASS] Canonical package, all section hashes, pinned contract and policy")
        fresh = replay(package, tools, repo, a.bwrap)
        compare(package, fresh)
        print("[PASS] Independently re-proved theorem and reproduced exact executable bytes")
        if a.mode == "build-test":
            count = selftests(package, fresh, sandbox)
            a.package.parent.mkdir(parents=True, exist_ok=True)
            # Publish only after all tests succeeded, with atomic replacement.
            with tempfile.NamedTemporaryFile(dir=a.package.parent, prefix=".rpk-", delete=False) as f:
                temp = Path(f.name)
                f.write(package.raw)
            try:
                os.replace(temp, a.package)
            finally:
                temp.unlink(missing_ok=True)
            require(bounded_read(a.package, MAX_PACKAGE) == package.raw, "package write mismatch")
            print(f"[PASS] All {count} negative package tests rejected")
            print("Saved:", a.package)
        describe(package, "REPLAY VERIFIED, reference development package")
        print("[PASS] Milestone 11 proof-carrying package conformance")
    except (Reject, OSError, subprocess.SubprocessError) as e:
        print("REJECT:", e, file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
RPK_SOURCE
cat > "$src/RPK-1.md" <<'RPK_STANDARD'
# RattleOS Proof-Carrying Package (RPK-1)
Milestone 11 — version 1, development transport profile

## Purpose and limits

RPK-1 binds a program's exact executable bytes to the source, contract, proof,
theorem, model identity, logic, toolchain, target and dependency identities.
A digest identifies bytes; it is not a proof of correctness. An RPK is a
candidate for verification, not an authorization to execute.

The first profile is deliberately restricted to the RCS-1 resource-accounting
reference from milestone 10B. Its executable is a Linux x86-64 static PIE.
Its formal evidence consists of the separate resource-charge theorem and a
complete small abstract RCS-1 example. There is not yet an executable-level
refinement proof of the full RCS-1 model, nor a whole-program resource/effect
contract for the Linux runtime. The package has `development-only` admission.
It CANNOT authorize execution in RattleOS trusted mode.

## Byte format

All integer fields in the envelope are unsigned little-endian.

| Offset | Length | Meaning |
|---|---:|---|
| 0 | 8 | ASCII magic `RATTLEP1` |
| 8 | 4 | Manifest byte length M |
| 12 | M | Canonical ASCII-encoded JSON manifest |
| 12+M | variable | Section contents, concatenated in manifest order |

There is no compression, archive extraction, path supplied by the author,
padding, trailing bytes, or implicit section. The manifest is bounded at
16 KiB, each section at 2 MiB and the whole package at 8 MiB in this profile.
Every section must be nonempty. Files are read once into a bounded snapshot.

Canonical JSON is defined for this profile as Python-compatible JSON sorted
by key, separated by ',' and ':' with no whitespace, ASCII escaping, and no
NaN/Infinity. Only the exact version-1 schema and pinned profile metadata are
accepted. Duplicate keys, extra/omitted fields, wrong types, duplicate
section names, noncanonical encoding, unsupported profiles, out-of-bounds
sizes, inconsistent digests and undeclared trailing bytes are rejected.
A section descriptor is exactly `name`, `size` (integer byte count), and
`sha256` (64 lowercase hex characters). There are nine sections, in order:

| Section | Content |
|---|---|
| standard | RCS-1/0.1 normative standard text |
| source | Rattle source, including resource-charge ensures clauses |
| proof | AnTT proof of generated Rattle obligations |
| schema-project | AnTT project identity and prescribed library mount |
| schema | AnTT RCS-1 schema and complete abstract example |
| logic-args | Ordered logic library names and sandbox paths |
| logic-hashes | Pinned Rattle logic identity manifest |
| theorem | Rattle theorem artifact |
| executable | Exact compiled ELF64 bytes |

The package identifier is SHA-256 of the complete envelope, manifest and
sections. All section digests are checked independently. The ID changes
if any byte changes. There is no embedded self-referential package hash and
no signature requirement in this development profile.

## Metadata and trusted policy

The manifest records format, version, profile, development admission
classification, standard version, crate, entry point, architecture, ABI,
object format, semantic-model identity section, proof coverage, toolchain
identities, dependencies and runtime/compiler parameters. For this profile
the dependency array must be empty (no package-level dependencies; the
logic and compiler/runtime assumptions are separate). The compiler
optimization fuel setting is zero; it is not an execution-time budget.
The verdict uses stack and table-space reservations of 1 MiB each.
A full RCS resource/effect grant is not established for this executable.

An OS-supplied verifier policy fixes the approved contract standard, source,
proof, schema/project, logic identities and toolchain hashes. The package's
metadata has no authority to modify this policy or the target. The narrow
source/proof pinning intentionally admits only the 10B reference program:
future profiles must specify acceptable contracts separately from particular
implementations and supply proved dependency/semantic binding. A package
cannot assert its own trusted status or promote its own dependencies.

## Verification procedure

1. Decode once from a bounded, immutable byte snapshot and validate the
   complete canonical envelope and manifest.
2. Recompute section hashes; compare exact declarations with the local
   reference policy. Reject malformed ELF identification.
3. Verify the locally installed AnTT and Rattle toolchain hashes. Check the
   packaged RCS schema under the known AnTT project in a fresh isolated
   temporary workspace with a read-only logic checkout and no network.
4. Independently run the pinned Rattle theorem checker with the exact
   packaged source and AnTT proof and pinned logic arguments/hashes.
   Compare the freshly generated theorem byte-for-byte to the supplied
   theorem. Do not deserialize a supplied theorem as trusted input.
5. Compile a verdict independently using the freshly checked theorem
   and pinned parameters. Compare the entire freshly generated executable
   byte-for-byte to the packaged executable.
6. Report the package ID and reference replay result. Never execute the
   supplied ELF during these operations.

A changed program accompanied by freshly recomputed hashes is insufficient.
Even if attacker-controlled theorem or ELF bytes have valid section hashes,
they must equal the locally reconstructed outputs. Verification failure
rejects the package. Inspection alone checks only structure and profile;
it must be explicitly labeled not proof-replayed.

A full verifier run uses a new temporary directory. In the conformance suite
only, negative packages with identical replay inputs are compared to the
fresh result already produced in that same verifier process; no external
verification cache or package-supplied success flag is trusted.

## Conformance tests

- Positive: exact previous milestone source, formal evidence, theorem and ELF
  rechecked and reproduced from scratch.
- Negative: ordinary ELF, bad magic, truncation, trailing data, raw tampering,
  oversized manifest, missing/duplicate sections, invalid JSON sizes, duplicate
  keys, noncanonical JSON, seven tampered/rehashed pinned inputs, changed
  runtime/target/dependency/toolchain metadata, self-asserted trusted status,
  rehashed forged theorem, rehashed modified ELF and substitution of the
  unverified C/assembly test harness.
- Packaging never writes executable permission to package contents, never
  launches the payload, and publishes the resulting candidate only after
  all tests succeed.

## Remaining trust and milestone 12

The verifier/parser is Python running on the host, not verified Rattle kernel
code. It trusts the pinned toolchain, logic and native-extension assumptions,
Linux/Bubblewrap isolation, host integrity and hardware. Exact deterministic
output is a reference-profile requirement; differing tool versions or builds
are rejected. This is not a cryptographic attestation against arbitrary host
modification.

Milestone 12 must connect a fail-closed decision to execution mapping; checked
bytes must be the same immutable bytes actually loaded. It must distinguish
this development profile from future complete RCS-1 trusted profiles: no
claim that a Linux reference package meets whole-system trusted mode. Kernel
admission, general dependency graphs, granted resources, complete machine
semantics, compiler/loader proofs and the verified boot chain remain future
milestones. The 0.0.7a development VM is unchanged in milestone 11.
RPK_STANDARD

# The verifier performs the proof replay in a new offline bwrap sandbox.
python3 -u "$src/rpk.py" "$mode" "$package" --sandbox "$sandbox" --repo "$repo" --bwrap "$bwrap_bin" 2>&1 | tee "$out/$mode.log"
if [[ "$mode" == build-test ]]; then
    cp "$src/RPK-1.md" "$lab/packages/RPK-1.md"
    echo "Format standard: $lab/packages/RPK-1.md"
    echo "Validation log: $out/build-test.log"
fi
