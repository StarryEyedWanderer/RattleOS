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
