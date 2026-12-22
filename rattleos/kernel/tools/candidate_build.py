#!/usr/bin/env python3
"""Replay the pinned Open Rattle candidate in an isolated development-only kernel profile."""
import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tempfile

import build as base
from proof_threads import proof_threads

K = base.K
REVISION = "4e520eef2f93859aea061e858b5d61e2b1b38e5c"
TOOL_HASHES = {
    "rattle": "a41ef2a36c4d7882bb1b60373277ee055e997f05e7b31bfffc967a52fa838cbc",
    "antt": "13f75c9cafcf62afcb8999bd4137e2f8fcd9ddabc7b791b3ff461a6ae374ecfd",
}
RPK_VERIFIER_SHA = "eeb38646b902c37d5da238f926688c351de8458dd4c402935eb4798e45948cd6"
PROFILE = "rcs1-resource-reference-linux-openrattle-dev-v1"
CHARGE = {
    "charge_status": bytes.fromhex("483bf77606b807000000c34885d27506b801000000c3482bfe483bd77606b803000000c333c0c3"),
    "charge_after": bytes.fromhex("483bf77604488bc6c34885d27504488bc6c3482bfe483bd77604488bc6c34803f2488bc6c3"),
}
LEAVES = (
    ("memory", "pagecore", "page", "export_allocator.py", "transition.bin",
     "if op == 1 { return 1; }", "if op == 1 { return 0; }"),
    ("sched", "schedcore", "sched", "export_scheduler.py", "pick.bin",
     "if ready1 == 1 { return 1; }", "if ready1 == 1 { return 0; }"),
    ("admission", "gatecore", "gate", "export_gate.py", "admit.bin",
     "if grant < 2 { return 0; }", "if grant < 2 { return 1; }"),
)


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


def git(repo, *args):
    return subprocess.check_output(["git", "-C", str(repo), *args], timeout=120)


def git_blob_sha(data):
    # Git SHA-1 object identity, in addition to the SHA-256 proof manifests.
    return hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()


def tracked_tree(repo):
    result = {}
    for record in git(repo, "ls-tree", "-r", "-z", "HEAD").split(b"\0"):
        if not record:
            continue
        metadata, filename = record.split(b"\t", 1)
        mode, kind, sha = metadata.decode("ascii").split()
        if kind == "blob":
            result[os.fsdecode(filename)] = (mode, sha)
    return result


def check_tracked_logic(repo, path, tracked):
    # Upstream intentionally symlinks libraries into vendored formal sources.
    # Check every link and final file against HEAD; do not follow arbitrary host paths.
    original = path
    seen = set()
    while True:
        require(path.is_relative_to(repo), f"Logic path escaped checkout: {path}")
        rel = path.relative_to(repo).as_posix()
        require(rel not in seen and len(seen) < 32, f"Cyclic logic link: {rel}")
        seen.add(rel)
        require(rel in tracked, f"Untracked logic source/target: {rel}")
        require(path.parent.resolve(strict=True) == path.parent, f"Symlinked logic directory: {rel}")
        mode, sha = tracked[rel]
        if mode == "120000":
            require(path.is_symlink(), f"Expected tracked symlink: {rel}")
            target = os.readlink(path)
            require(not os.path.isabs(target), f"Absolute logic link: {rel}")
            require(git_blob_sha(os.fsencode(target)) == sha, f"Modified logic link: {rel}")
            path = Path(os.path.abspath(path.parent/target))
            continue
        require(mode in ("100644", "100755") and not path.is_symlink() and path.is_file(),
                f"Expected tracked regular logic file: {rel}")
        require(original.resolve(strict=True) == path, f"Logic link resolution differs: {original.relative_to(repo)}")
        require(git_blob_sha(path.read_bytes()) == sha, f"Modified logic content: {rel}")
        return


def declared_logic_roots(repo):
    # Mirror logic-setup.py's fixed label mapping, reading the pinned BUILD file.
    description = git(repo, "show", "HEAD:rattle/bazel/BUILD.bazel")
    require((repo/"rattle/bazel/BUILD.bazel").read_bytes() == description, "Logic BUILD description changed")
    special = {"std":"lib", "native":"lib/native", "collections":"port/collections",
               "seplogic":"port/seplogic", "text":"lib/native-text", "reals":"lib/reals"}
    matches = re.findall(r'"//(antt:[^"]+|logic/[^"]+)":\s*"([^"]+)"', description.decode("utf-8"))
    require(len(matches) == 42 and len({name for _, name in matches}) == 42,
            "Candidate logic library list differs")
    for label, name in matches:
        if name == "RattleCallTable":
            yield Path("rattle/build/call-table/src"), True
        elif label.startswith("antt:"):
            yield Path("antt")/special[name]/"src", False
        else:
            yield Path("rattle")/label.split(":")[0]/"src", False


def check_checkout(repo):
    require(git(repo, "rev-parse", "HEAD").decode().strip() == REVISION, "Candidate revision differs")
    require(not git(repo, "status", "--porcelain", "--untracked-files=no").strip(), "Candidate has tracked changes")
    require(git(repo, "rev-parse", "--show-object-format").strip() == b"sha1", "Unsupported Git object format")
    tracked = tracked_tree(repo)
    for relative, generated in declared_logic_roots(repo):
        root = repo/relative
        require(root.is_relative_to(repo) and root.is_dir() and root.resolve() == root,
                f"Unexpected logic root: {relative}")
        paths = sorted(root.rglob("*.antt"))
        require(paths, f"Empty logic root: {relative}")
        for path in paths:
            if generated:
                # The call table is generated by bootstrap; its SHA-256 manifest
                # is checked against fresh migration and recorded separately.
                require(path.is_file() and not path.is_symlink() and path.resolve() == path,
                        f"Unexpected generated call-table path: {path.relative_to(repo)}")
            else:
                check_tracked_logic(repo, path, tracked)
    print("[PASS] Declared logic sources and pinned vendored links checked", flush=True)
    for name, path in tool_paths(repo).items():
        base.check_hash(path, TOOL_HASHES[name])


def tool_paths(repo):
    return {"rattle": repo/"rattle/build/rattle", "antt": repo/"rattle/build/cargo/release/antt"}


def load_rpk(logic_args, logic_hashes):
    # Isolated module instance: no change to the historical source, its policy,
    # or its normal imports. The candidate package cannot supply the policy.
    path = base.TOOLS/"rpk.py"
    base.check_hash(path, RPK_VERIFIER_SHA)
    spec = importlib.util.spec_from_file_location("candidate_rpk_policy", path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    module.TOOL_HASHES = dict(TOOL_HASHES)
    module.PINNED_INPUTS = {**module.PINNED_INPUTS,
        "logic-args": base.digest(logic_args), "logic-hashes": base.digest(logic_hashes)}
    module.META = {**module.META, "profile": PROFILE, "toolchain": module.TOOL_HASHES,
                   "candidate_revision": REVISION}
    return module


def check_logic(repo, work, expected):
    out = Path(tempfile.mkdtemp(prefix="logic-check-", dir=work))
    base.run(sys.executable, "-E", "-B", K.parent/"tools/logic-setup.py", repo, out)
    for name in ("logic.args", "logic.hashes"):
        require((out/name).read_bytes() == (expected/name).read_bytes(), f"Candidate logic manifest drift: {name}")
    check_checkout(repo)
    shutil.rmtree(out)


def run_migration(repo, work):
    # Fresh proof replay; do not accept an arbitrary supplied prior log.
    migration_root = work/"migration"
    migration_root.mkdir()
    env = {**os.environ, "TMPDIR": str(migration_root)}
    subprocess.run(["bash", str(K.parent/"tools/migration-check.sh"), str(repo)],
                   env=env, check=True, timeout=3600)
    dirs = list(migration_root.glob("rattleos-migration.*"))
    require(len(dirs) == 1 and dirs[0].is_dir(), "Missing or ambiguous fresh migration evidence")
    evidence = dirs[0]
    require((evidence/"revision.txt").read_text().strip() == REVISION, "Migration revision differs")
    for name, want in TOOL_HASHES.items():
        base.check_hash(evidence/"tools"/name, want)
    require((evidence/"evidence.sha256").is_file(), "Incomplete migration evidence")
    require((evidence/"proof-threads.txt").read_text().strip() == str(proof_threads()),
            "Migration proof worker setting differs")
    return evidence


def proof_options(out, crate):
    return ["--threads", str(proof_threads()), "--crate-name", crate, "--logic-hashes", "/out/logic.hashes",
            *[v for line in (out/"logic.args").read_text().splitlines() for v in ("--logic", line)]]


def prove(box, out, crate, name):
    common = proof_options(out, crate)
    base.run(*box, "/tool/rattle", "theorem", *common, "--output", f"/out/{name}.theorem",
             "--antt", "Lib.antt=/probe/Lib.antt", "/probe/main.rt")
    base.run(*box, "/tool/rattle", "verdict", "--fuel", "0", "--no-fallback", *common,
             "--output", f"/out/{name}-linux", "--table-space", "1048576", "--stack-size", "1048576",
             f"/out/{name}.theorem")
    # Candidate-produced Linux ELFs are never executed. Only previously audited
    # byte-identical leaves may enter the native tests or guest.
    for suffix in (".theorem", "-linux"):
        require((out/(name+suffix)).stat().st_size > 0, f"Missing candidate artifact {name+suffix}")


def negative_proof(repo, tools, bwrap, work, out, src, crate, name, before, after):
    bad = work/("negative-"+name)
    shutil.copytree(src, bad)
    main = bad/"main.rt"
    text = main.read_text()
    require(text.count(before) == 1, "Negative fixture substitution ambiguous")
    main.write_text(text.replace(before, after, 1))
    box = base.sandbox_command(bwrap, tools, repo, bad, out)
    cmd = [*box, "/tool/rattle", "theorem", *proof_options(out, crate),
           "--output", f"/out/{name}-bad.theorem", "--antt", "Lib.antt=/probe/Lib.antt", "/probe/main.rt"]
    result = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=900)
    (out/(name+"-negative.log")).write_bytes(result.stdout)
    require(result.returncode != 0 and b"goal does not follow" in result.stdout
            and not (out/(name+"-bad.theorem")).exists(), f"Negative proof failed unexpectedly or was admitted: {name}")
    print(f"[PASS] Rejected false {name} implementation", flush=True)


def schema_check(box):
    result = subprocess.run([*box, "/tool/antt", "check", "--no-cache", "-j", str(proof_threads()), "/probe/schema/src"],
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=900)
    print(result.stdout.decode(errors="replace"), end="", flush=True)
    require(result.returncode == 0 and b"23 declaration(s) admitted, 0 rejected, 0 with holes" in result.stdout,
            "Incomplete candidate schema proof")


def package_sections(rpk, src, out):
    paths = {"standard": src/"RCS-1.md", "source": src/"main.rt", "proof": src/"Lib.antt",
             "schema-project": src/"schema/antt-project.json", "schema": src/"schema/src/Lib.antt",
             "logic-args": out/"logic.args", "logic-hashes": out/"logic.hashes",
             "theorem": out/"contracts.theorem", "executable": out/"contracts-linux"}
    for name, expected in rpk.PINNED_INPUTS.items():
        base.check_hash(paths[name], expected)
    return {name: rpk.bounded_read(paths[name], rpk.MAX_SECTION) for name in rpk.NAMES}


def build_package(rpk, repo, tools, bwrap, work, out):
    src = K/"admission/reference"
    box = base.sandbox_command(bwrap, tools, repo, src, out)
    schema_check(box)
    prove(box, out, "rcscore", "contracts")
    package = rpk.parse(rpk.pack(package_sections(rpk, src, out)))
    # Independent replay uses only validated package inputs, never the supplied
    # theorem or executable. Reproduce both outputs with no compiler fallback.
    with tempfile.TemporaryDirectory(prefix="package-replay-", dir=work) as tmp:
        replay = Path(tmp)
        source, result = replay/"src", replay/"out"
        source.mkdir()
        result.mkdir()
        fixed = {"standard": source/"RCS-1.md", "source": source/"main.rt", "proof": source/"Lib.antt",
                 "schema-project": source/"schema/antt-project.json", "schema": source/"schema/src/Lib.antt",
                 "logic-args": result/"logic.args", "logic-hashes": result/"logic.hashes"}
        for name, path in fixed.items():
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(package.sections[name])
        box2 = base.sandbox_command(bwrap, tools, repo, source, result)
        schema_check(box2)
        prove(box2, result, "rcscore", "contracts")
        fresh = rpk.Replay(rpk.inputs(package), rpk.bounded_read(result/"contracts.theorem", rpk.MAX_SECTION),
                           rpk.bounded_read(result/"contracts-linux", rpk.MAX_SECTION))
        rpk.compare(package, fresh)
        # Original negative suite includes an ordinary, unrelated ELF.
        deny = work/"output/contracts/native-test"
        deny.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(out/"hello.elf", deny)
        count = rpk.selftests(package, fresh, work)
        require(count == 26, f"Unexpected negative case count: {count}")
        print("[PASS] Independently reproduced candidate RPK and all 26 negative tests", flush=True)
    (out/"reference.rpk").write_bytes(package.raw)
    return package


def elf_leaf(raw, name, expected):
    """Locate one exact audited executable function by ELF64 symbol and file offset."""
    require(len(raw) >= 64 and len(raw) < 2*1024*1024 and raw[:6] == b"\x7fELF\x02\x01", "Invalid ELF64")
    h = struct.unpack_from("<16sHHIQQQIHHHHHH", raw)
    require(h[1] in (2,3) and h[2] == 62 and h[11] == 64 and 0 < h[12] < 4096, "Unexpected ELF header")
    require(h[6]+64*h[12] <= len(raw), "Truncated section table")
    sections = [struct.unpack_from("<IIQQQQIIQQ", raw, h[6]+64*i) for i in range(h[12])]
    def contents(s):
        require(s[4]+s[5] <= len(raw), "Section outside ELF")
        return raw[s[4]:s[4]+s[5]]
    matches = []
    for s in sections:
        if s[1] != 2:
            continue
        require(s[9] == 24 and s[5] % 24 == 0 and s[6] < len(sections), "Bad symbol table")
        strings = contents(sections[s[6]])
        for n, info, other, idx, value, size in struct.iter_unpack("<IBBHQQ", contents(s)):
            end = strings.find(b"\0", n)
            require(n < len(strings) and end >= n, "Malformed symbol name")
            if strings[n:end] != name.encode():
                continue
            require(info & 15 == 2 and 0 < idx < len(sections), "Leaf not a defined function")
            t = sections[idx]
            require(t[1] == 1 and t[2] & 4 and size == len(expected), "Leaf code section/size differs")
            delta = value-t[3]
            require(0 <= delta and delta+size <= t[5], "Leaf exceeds code section")
            actual = contents(t)[delta:delta+size]
            require(actual == expected, f"Changed audited machine code: {name}, sha256={hashlib.sha256(actual).hexdigest()}")
            matches.append(t[4]+delta)
    require(len(matches) == 1, f"Expected one exact leaf: {name}")
    return matches[0]


def c_bytes(data):
    return "{" + ",".join("0x%02x" % b for b in data) + "}"


def prepare_candidate_package(rpk, package, out):
    """Bind only a freshly re-proved package and two unchanged scalar leaf slices."""
    raw = (out/"reference.rpk").read_bytes()
    require(raw == package.raw, "Candidate package changed since independent replay")
    require(rpk.parse(raw).id == package.id, "Candidate package identity mismatch")
    elf = package.sections["executable"]
    start = len(raw)-len(elf)
    require(raw[start:] == elf, "Executable section not at canonical package end")
    offsets = {name: start+elf_leaf(elf, "rcscore::"+name, expected) for name, expected in CHARGE.items()}
    for name, off in offsets.items():
        require(raw[off:off+len(CHARGE[name])] == CHARGE[name], "Package instruction mismatch")
        print(f"[PASS] Exact candidate charge leaf: {name} ({len(CHARGE[name])} bytes)", flush=True)
        (out/(name+".bin")).write_bytes(CHARGE[name])
    sha = hashlib.sha256(elf).hexdigest()
    manifest_end = 12+struct.unpack_from("<I", raw, 8)[0]
    require(raw[12:manifest_end].count(sha.encode()) == 1, "Ambiguous executable digest")
    digest_offset = raw.index(sha.encode(), 12, manifest_end)
    forge = bytearray(raw)
    forge[offsets["charge_status"]] ^= 1
    forged_digest = hashlib.sha256(forge[start:]).hexdigest().encode()
    forge[digest_offset:digest_offset+64] = forged_digest
    # Header keeps strict mode deny-all; no wildcard identities or package-provided offsets.
    out.joinpath("package_id.h").write_text(f"""#ifndef PACKAGE_ID_H
#define PACKAGE_ID_H
#define RPK_SIZE {len(raw)}u
#define RPK_ID "{package.id}"
#define LEAF_STATUS_OFF {offsets["charge_status"]}u
#define LEAF_STATUS_LEN {len(CHARGE["charge_status"])}u
#define LEAF_AFTER_OFF {offsets["charge_after"]}u
#define LEAF_AFTER_LEN {len(CHARGE["charge_after"])}u
#define FORGE_DIGEST_OFF {digest_offset}u
#define FORGE_BYTE_OFF {offsets["charge_status"]}u
static const uint8_t package_id[32]={c_bytes(bytes.fromhex(package.id))};
static const uint8_t forged_digest[64]={c_bytes(forged_digest)};
#endif
""")
    # Native test must call the exact same slice as the guest, not old hard-coded offsets.
    orig = (base.TESTS/"gate_native.S").read_text()
    for name, old in (("charge_status", '278149,39'), ("charge_after", '278197,37')):
        needle = '.incbin "reference.rpk",'+old
        require(orig.count(needle) == 1, "Historical native fixture changed")
        orig = orig.replace(needle, f'.incbin "reference.rpk",{offsets[name]},{len(CHARGE[name])}')
    generated = out/"candidate-gate-native.S"
    generated.write_text(orig)
    return generated


def charge_native_test(work, out):
    # Extract only the original native test and adapter; check_repository verifies
    # the immutable source identity before this extraction.
    script = (K.parent/"milestones/rattleos-contracts.sh").read_text()
    fixtures = work/"charge-test"
    fixtures.mkdir()
    for name in ("native-leaves.S", "native-test.c"):
        match = re.search(r'(?m)^\s*cat > "\$src/'+re.escape(name)+r'" <<\x27([^\x27]+)\x27\n', script)
        require(match is not None, "Missing historical charge test")
        end = script.index("\n"+match.group(1)+"\n", match.end())
        (fixtures/name).write_text(script[match.end():end+1])
    base.run("as", "--64", fixtures/"native-leaves.S", "-o", "charge-native.o", cwd=out)
    base.run("gcc", *base.NATIVE_FLAGS, fixtures/"native-test.c", base.TESTS/"start.S",
             "charge-native.o", "-o", "charge-test", cwd=out)


def main():
    require(__debug__, "Python assertions must be enabled")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, default=Path.home()/"src/open-rattle-candidate")
    parser.add_argument("--run", action="store_true", help="Boot offline QEMU after all candidate checks")
    profiles = parser.add_mutually_exclusive_group()
    profiles.add_argument("--loader15", action="store_true", help="Enable the milestone 15 loader foundation profile")
    profiles.add_argument("--target16", action="store_true", help="Enable the milestone 16 freestanding target profile")
    profiles.add_argument("--memory17", action="store_true", help="Enable milestone 17 ownership and privilege profile")
    profiles.add_argument("--irq18", action="store_true", help="Enable milestone 18 interrupt and scheduler profile")
    profiles.add_argument("--trust19", action="store_true", help="Enable milestone 19 kernel trust foundation")
    profiles.add_argument("--storage20", action="store_true", help="Enable milestone 20 persistent storage profile")
    profiles.add_argument("--device21", action="store_true", help="Enable milestone 21 checked device capabilities")
    profiles.add_argument("--sys22", action="store_true", help="Enable milestone 22 contract syscall ABI")
    a = parser.parse_args()
    threads = proof_threads()
    # Resolve auto once before creating sandboxes. Every fresh replay, including
    # migration and independent package replay, uses the same worker setting.
    os.environ["RATTLE_THREADS"] = str(threads)
    print(f"Host proof workers: {threads} (QEMU guest remains one vCPU)", flush=True)
    repo = a.repo.resolve()
    bwrap = "bwrap"
    for cmd in ("git", "bash", "gcc", "as", "ld", "objcopy", "nice", "bwrap", "timeout", "sha256sum",
                *(("objdump","nm") if (a.device21 or a.sys22) else ()),
                *(("qemu-system-x86_64",) if a.run else ())):
        require(shutil.which(cmd), f"Missing host command: {cmd}")
    base.run(sys.executable, "-E", "-B", K.parent/"tests/check_repository.py")
    base.run(sys.executable, "-E", "-B", base.TOOLS/"check_layout.py")
    check_checkout(repo)
    outroot = K/"build"
    outroot.mkdir(exist_ok=True)
    work = Path(tempfile.mkdtemp(prefix="sys22-kernel-" if a.sys22 else "device21-kernel-" if a.device21 else "storage20-kernel-" if a.storage20 else "trust19-kernel-" if a.trust19 else "irq18-kernel-" if a.irq18 else "memory17-kernel-" if a.memory17 else "target16-kernel-" if a.target16 else "loader15-kernel-" if a.loader15 else "candidate-kernel-", dir=outroot))
    out = work/"out"
    out.mkdir()
    print(f"Candidate workspace: {work}", flush=True)
    print("DEVELOPMENT ONLY: fresh Open Rattle replay; historical policy unchanged", flush=True)
    evidence = run_migration(repo, work)
    tools = evidence/"tools"
    for name in ("logic.args", "logic.hashes"):
        shutil.copyfile(evidence/"out"/name, out/name)
    check_logic(repo, work, out)
    rpk = load_rpk(out/"logic.args", out/"logic.hashes")
    base.build_fixture(out)
    try:
        package = build_package(rpk, repo, tools, bwrap, work, out)
    except rpk.Reject as e:
        raise RuntimeError(f"Candidate package rejected: {e}") from e
    import rpk as historical
    try:
        historical.parse(package.raw)
    except historical.Reject as e:
        require(str(e) in ("unexpected/missing metadata", "unsupported or altered verifier profile metadata"),
                "Unexpected historical-policy rejection")
        print("[PASS] Historical profile rejects candidate package", flush=True)
    else:
        raise RuntimeError("Historical profile accepted candidate package")
    for folder, crate, name, exporter, leaf, before, after in LEAVES:
        src = K/folder/"proof"
        print(f"Replaying candidate {crate} theorem...", flush=True)
        prove(base.sandbox_command(bwrap, tools, repo, src, out), out, crate, name)
        negative_proof(repo, tools, bwrap, work, out, src, crate, name, before, after)
        base.py(exporter, "extract", out/(name+"-linux"), out/leaf)
        base.check_hash(out/leaf, base.CHECKS[leaf])
    generated = prepare_candidate_package(rpk, package, out)
    if a.sys22:
        import sys_build
        import storage_build
        import target_build
        sys_build.prepare(repo, tools, bwrap, work, out, evidence, prove, negative_proof, elf_leaf)
    elif a.device21:
        import device_build
        import storage_build
        import target_build
        device_build.prepare(repo, tools, bwrap, work, out, evidence, prove, negative_proof, elf_leaf)
    elif a.storage20:
        import storage_build
        import target_build
        storage_build.prepare(repo, tools, bwrap, work, out, evidence, prove, negative_proof, elf_leaf)
    elif a.trust19:
        import trust_build
        import target_build
        trust_build.prepare(repo, tools, bwrap, work, out, evidence, prove, negative_proof, elf_leaf)
    elif a.irq18:
        import irq_build
        import target_build
        irq_build.prepare(repo, tools, bwrap, work, out, evidence, prove, negative_proof, elf_leaf)
    elif a.memory17:
        import memory_build
        import target_build
        memory_build.prepare(repo, tools, bwrap, work, out, evidence, prove, negative_proof, elf_leaf)
    elif a.target16:
        import target_build
        target_build.prepare(repo, tools, bwrap, work, out, evidence, prove, negative_proof, elf_leaf)
    elif a.loader15:
        import loader_build
        loader_build.prepare(repo, tools, bwrap, work, out, prove, negative_proof, elf_leaf)
    else:
        base.link_checked_payloads(out)
    base.build_native_tests(out, gate_source=generated)
    charge_native_test(work, out)
    box = base.sandbox_command(bwrap, tools, repo, K, out)
    for name in ("allocator-test", "scheduler-test", "gate-test", "iret-test", "charge-test"):
        base.run(*box, f"/out/{name}")
        print(f"[PASS] {name}", flush=True)
    print("[PASS] 404096 resource transitions cross-checked", flush=True)
    if a.loader15 or a.target16 or a.memory17 or a.irq18 or a.trust19 or a.storage20 or a.device21 or a.sys22:
        base.run(*box, "/out/loader-test")
        print("[PASS] Loader transition native tests: 263475 vectors and six-phase sequence", flush=True)
    if a.target16 or a.memory17 or a.irq18 or a.trust19 or a.storage20 or a.device21 or a.sys22:
        base.run(*box, "/out/rfx-test")
        print("[PASS] RFX-2: 248832 ABI vectors; 204394 direct-object calls over two layouts", flush=True)
    if a.memory17 or a.irq18 or a.trust19 or a.storage20 or a.device21 or a.sys22:
        base.run(*box, "/out/memory17-test")
        print("[PASS] Memory17: 6561 ownership vectors, 257 flag vectors, 16785412 frame-pair vectors", flush=True)
    if a.irq18 or a.trust19 or a.storage20 or a.device21 or a.sys22:
        base.run(*box, "/out/irq18-test")
        print("[PASS] IRQ18: 6018 grant vectors, 66560 debit vectors, 24960 route vectors, 4225 composed schedules", flush=True)
    if a.trust19 or a.storage20 or a.device21 or a.sys22:
        base.run(*box, "/out/trust19-test")
        print("[PASS] Trust19: 684134 page flag, 12582930 boot span, 2149433 record vectors; parser and allocator tests", flush=True)
    if a.storage20 or a.device21 or a.sys22:
        base.run(*box, "/out/storage20-test")
        print("[PASS] Storage20: 66193 recover, 4513 sector, 134340 version vectors; 2052 interrupted-write prefixes and negative controls", flush=True)
    if a.device21 or a.sys22:
        base.run(*box, "/out/device21-test")
        base.run(*box, "/out/device21-ata-test")
        print("[PASS] Device21: 3671347 port, 353857 command, 17555 event vectors; 41000 mocked I/O wrappers, complete transfer/flush sequences, actual ATA adapter mock and timed-out poll", flush=True)
    if a.sys22:
        base.run(*box, "/out/sys22-test")
        base.run(*box, "/out/sys22-frame-test")
        print("[PASS] SYS22: 435872 policy vectors, 32768 adapter sequences, malformed frame and bounded UART failure controls", flush=True)
    check_logic(repo, work, out)
    for name, want in TOOL_HASHES.items():
        base.check_hash(tools/name, want)
    result = {"profile": PROFILE, "trusted_admission": False, "revision": REVISION,
              "migration": "passed", "schema_and_kernel_replay": "passed", "package_negative_tests": 26,
              "kernel_negative_proofs": 3, "native_tests": "passed", "qemu": "not-run",
              "host_proof_threads": threads,
              "toolchain_sha256": TOOL_HASHES,
              "logic_sha256": {n:base.digest(out/n) for n in ("logic.args","logic.hashes")},
              "artifacts_sha256": {p.name:base.digest(p) for p in sorted(out.iterdir()) if p.is_file()}}
    if a.loader15 or a.target16 or a.memory17 or a.irq18 or a.trust19 or a.storage20 or a.device21 or a.sys22:
        result["kernel_profile"] = "loader15-development-only"
        result["loader_proof"] = "passed; exact audited 34-byte leaf"
        result["kernel_negative_proofs"] = 4
        result["loader_native_vectors"] = 263475
    if a.target16 or a.memory17 or a.irq18 or a.trust19 or a.storage20 or a.device21 or a.sys22:
        result["kernel_profile"] = "target16-development-only"
        result["kernel_negative_proofs"] = 5
        result["rfx_machine_model"] = "two exact layouts; original and alternate checked"
        result["rfx_alternate_negative_models"] = 2
        result["rfx_abi_vectors"] = 248832
        result["rfx_native_calls"] = 204394
        result["rfx_grant"] = target_build.MINIMUM
    if a.memory17 or a.irq18 or a.trust19 or a.storage20 or a.device21 or a.sys22:
        result["kernel_profile"] = "memory17-development-only"
        result["kernel_negative_proofs"] = 8
        result["memory17_native_vectors"] = {"ownership": 6561, "flags": 257, "pairs": 4097**2+3}
        result["memory17_scope"] = "single CPU, fixed 3584-frame pool; source proof + exact bytes; hardware claims require boot"
    if a.irq18 or a.trust19 or a.storage20 or a.device21 or a.sys22:
        result["kernel_profile"] = "irq18-development-only"
        result["kernel_negative_proofs"] = 11
        result["irq18_native_vectors"] = {"grant":6018,"debit":66560,"route":24960,"schedules":4225}
        result["irq18_scope"] = "single CPU; finite serviced PIT-tick grants and observed interrupt classification, not wall time/hardware proof"
    if a.trust19 or a.storage20 or a.device21 or a.sys22:
        result["kernel_profile"] = "trust19-development-only"
        result["kernel_negative_proofs"] = 14
        result["trust19_native_vectors"] = {"flags": 11**3*514, "spans": 2097154*6+6, "records": 129**3+14**3}
        result["trust19_scope"] = "early kernel RX/RO-NX/RW-NX, boot bounds, exact policy leaves; partial trust inventory, not whole-kernel proof"
    if a.storage20 or a.device21 or a.sys22:
        result["kernel_profile"] = "storage20-development-only"
        result["kernel_negative_proofs"] = 17
        result["storage20_native_vectors"] = {"recover":257**2+12**2,"sector":257*17+12**2,"version":257*4*129+12**3,"crash_prefixes":4*513}
        result["storage20_scope"] = "one dedicated PIIX IDE disk; proved scalar policy and bounded native crash-model tests, conditional on isolated sector writes and flush; hardware proof pending"
    if a.device21 or a.sys22:
        result["kernel_profile"] = "device21-development-only"
        result["kernel_negative_proofs"] = 20
        result["device21_native_vectors"] = {"ports":8*65536*7+11**3,"commands":4*4*256*66+17**4,"events":7*258*7+17**3,"mock_wrappers":8*1025*5}
        result["device21_scope"] = "explicit kernel call-site port capability, direction and width; bounded ATA phases and poll counts; no device/CPU/model or arbitrary entry proof"
    if a.sys22:
        result["kernel_profile"] = "sys22-development-only"
        result["kernel_negative_proofs"] = 24
        result["sys22_policy_vectors"] = 435872
        result["sys22_adapter_sequences"] = 32768
        result["sys22_model"] = {"declarations":27,"dependencies":46,"negative_models":2,"scope":"exact shim path with abstract syscall replies"}
    def record():
        out.joinpath("evidence.json").write_text(json.dumps(result, indent=2)+"\n")
    out.joinpath("kernel.sha256").write_text(base.digest(out/"kernel.elf")+"\n")
    record()
    print(f"[PASS] Candidate development kernel built: {out/'kernel.elf'}", flush=True)
    print("No production authorization; old build and policy unchanged.", flush=True)
    if a.run:
        print("Starting offline QEMU candidate kernel. Use poweroff to exit.", flush=True)
        if a.storage20 or a.device21 or a.sys22:
            storage_build.qemu(out/"kernel.elf")
        else:
            base.qemu(out/"kernel.elf")
        result["qemu"] = "success-port"
        record()
        print("[PASS] Candidate kernel boot and shutdown conformance", flush=True)
        if a.loader15:
            print("[PASS] Milestone 15 loader foundation boot and shutdown conformance", flush=True)
        if a.target16:
            print("[PASS] Milestone 16 freestanding target boot and shutdown conformance", flush=True)
        if a.memory17:
            print("[PASS] Milestone 17 memory and privilege boot and shutdown conformance", flush=True)
        if a.irq18:
            print("[PASS] Milestone 18 interrupt and scheduler boot and shutdown conformance", flush=True)
        if a.trust19:
            print("[PASS] Milestone 19 kernel trust boot and shutdown conformance", flush=True)
        if a.storage20:
            print("[PASS] Milestone 20 persistent storage boot and shutdown conformance", flush=True)
        if a.device21:
            print("[PASS] Milestone 21 device boundary boot and shutdown conformance", flush=True)
        if a.sys22:
            print("[PASS] Milestone 22 contract syscall boot and shutdown conformance", flush=True)


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, OSError, ValueError, struct.error, subprocess.SubprocessError) as e:
        print(f"CANDIDATE NOT QUALIFIED: {e}", file=sys.stderr)
        sys.exit(1)
