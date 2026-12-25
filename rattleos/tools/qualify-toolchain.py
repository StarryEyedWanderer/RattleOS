#!/usr/bin/env python3
"""Rehearse a new upstream compiler without changing any active RattleOS pins.

The bootstrap executes the pinned upstream source as the local user. The proof
rehearsal uses the existing sandbox and exact historical code/model checks.
A rehearsal is evidence for review, not authorization to execute a new kernel.
"""
import argparse
import difflib
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile

UPSTREAM = "https://github.com/openrattleorg/rattle.git"
REVISION = "ee747957dc45cf5ed9d8c9a964992a070a7ed62d"
PREVIOUS = "4e520eef2f93859aea061e858b5d61e2b1b38e5c"
BASELINE = "cb9d3eea4ca6169670a6cf8fbf6b0b4f0e3bbd3a"
RUST_TOOLCHAIN = "nightly-2026-08-15"
OLD_HASHES = {
    "rattle": "a41ef2a36c4d7882bb1b60373277ee055e997f05e7b31bfffc967a52fa838cbc",
    "antt": "13f75c9cafcf62afcb8999bd4137e2f8fcd9ddabc7b791b3ff461a6ae374ecfd",
}
OLD_HEADER = "b742238308a7295c"
OLD_PROFILE = "rcs1-resource-reference-linux-openrattle-dev-v1"
PROFILE = "rcs1-resource-reference-linux-openrattle-rehearsal-ee747957"
OS = Path(__file__).resolve().parents[2]
# Retain the original directory name to reuse the existing Cargo cache.
DEFAULT = Path.home() / "src/open-rattle-qualification-f463f468"
TOOLS = ("git", "python3", "sha256sum", "bash", "diff", "nice", "bwrap",
         "timeout", "gcc", "as", "ld", "objcopy", "objdump", "nm")


def need(condition, message):
    if not condition:
        raise RuntimeError(message)


def run(*args, cwd=None, env=None, timeout=None):
    subprocess.run([str(a) for a in args], cwd=cwd, env=env, timeout=timeout, check=True)


def git(repo, *args):
    return subprocess.check_output(["git", "-C", str(repo), *args], timeout=180)


def sha(path):
    need(path.is_file() and not path.is_symlink() and path.resolve() == path,
         f"Expected regular file: {path}")
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1024*1024), b""):
            h.update(block)
    return h.hexdigest()


def log_run(args, path, cwd=None, env=None):
    print(f"Log: {path}", flush=True)
    with path.open("xb") as log:
        with subprocess.Popen([str(a) for a in args], cwd=cwd, env=env,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT) as process:
            for block in iter(lambda: process.stdout.read1(65536), b""):
                log.write(block)
                log.flush()
                sys.stdout.buffer.write(block)
                sys.stdout.buffer.flush()
            result = process.wait()
    need(result == 0, f"Command failed ({result}); inspect {path}")


def check_source(repo):
    need(repo.is_dir() and repo.resolve() == repo, "Checkout must be a real directory")
    need(git(repo, "rev-parse", "HEAD").decode().strip() == REVISION,
         f"Candidate must be pinned to {REVISION}")
    need(git(repo, "remote", "get-url", "origin").decode().strip() == UPSTREAM,
         "Candidate origin differs")
    need(not git(repo, "status", "--porcelain", "--untracked-files=normal").strip(),
         "Candidate has tracked changes or nonignored untracked files; refusing to build or use it")
    need(git(repo, "rev-parse", "--show-object-format").strip() == b"sha1",
         "Unexpected Git object format")
    run("git", "-C", repo, "merge-base", "--is-ancestor", PREVIOUS, REVISION)


def checkout(repo):
    if not repo.exists():
        repo.parent.mkdir(parents=True, exist_ok=True)
        run("git", "clone", "--no-checkout", UPSTREAM, repo)
        run("git", "-C", repo, "checkout", "--detach", REVISION)
    check_source(repo)


def generated_header(repo):
    path = repo/"rattle/build/compiler/cli/source-hash/src/lib.rt"
    sha(path)
    result = re.fullmatch(r'#!\[dialect\(Rust\)\]\n'
                          r'pub const HASH: &\[u8\] = b"([0-9a-f]{16})";\n',
                          path.read_text())
    need(result is not None, "Unexpected generated compiler source-hash format")
    return result.group(1)


def identities(repo):
    check_source(repo)
    root = repo/"rattle/build"
    # Upstream itself compares all of stage4/stage5; repeat that comparison.
    run("diff", "--recursive", "--brief", root/"stage4", root/"stage5")
    compiler = sha(root/"rattle")
    need(compiler == sha(root/"stage4/rattle") == sha(root/"stage5/rattle"),
         "Installed compiler does not match the fixed point")
    return {"rattle": compiler, "antt": sha(root/"cargo/release/antt")}, generated_header(repo)


def bootstrap(repo):
    for name in (*TOOLS, "cargo", "rustup"):
        need(shutil.which(name), f"Missing host command: {name}")
    checkout(repo)
    # Upstream fixed a stale reference-type copy in the selected revision.
    # Detect any recurrence before spending time compiling AnTT.
    run("bash", "reference/mounts/generate.sh", "--check", cwd=repo/"rattle")
    env = dict(os.environ)
    # Do not inherit host overrides that could switch to Windows, another x86
    # model, or a wrapper that runs outside the intended bootstrap.
    for name in ("TARGET", "X86_MODEL", "RUN_UNDER", "ANTT", "TIME",
                 "MAX_TYPE_DEPTH", "SEARCH_DEPTH", "MAX_MACRO_DEPTH", "RUSTUP_TOOLCHAIN"):
        env.pop(name, None)
    toolchain = (repo/"antt/rust-toolchain.toml").read_text()
    need(f'channel = "{RUST_TOOLCHAIN}"' in toolchain, "Rust toolchain pin changed")
    env["RUSTUP_TOOLCHAIN"] = RUST_TOOLCHAIN
    # Stage1 automatically uses available memory. Limit Cargo only by default
    # (not proof threads); the user's host has less RAM than upstream recommends.
    env.setdefault("CARGO_BUILD_JOBS", "4")
    run("rustup", "target", "add", "x86_64-unknown-linux-musl", "--toolchain", RUST_TOOLCHAIN, cwd=repo/"antt", env=env)
    logdir = Path(tempfile.mkdtemp(prefix="open-rattle-bootstrap-", dir=repo.parent))
    log = logdir/"bootstrap.log"
    print(f"Independent build of {REVISION}; old compiler is not used", flush=True)
    log_run(["bash", "./bootstrap.sh"], log, cwd=repo/"rattle", env=env)
    hashes, header = identities(repo)
    print(json.dumps({"revision": REVISION, "toolchain_sha256": hashes,
                      "source_hash": header, "bootstrap_log": str(log),
                      "fixed_point": "stage4=stage5", "authorized": False}, indent=2))
    print("Bootstrap complete. Run the rehearsal command next.", flush=True)


def rewrite_once(src, before, after, name):
    need(src.count(before) == 1, f"Unexpected baseline {name}")
    return src.replace(before, after, 1)


def substitutions(hashes, header):
    need(set(hashes) == set(OLD_HASHES) and
         all(re.fullmatch("[0-9a-f]{64}", value) for value in hashes.values()),
         "Invalid observed tool hashes")
    need(re.fullmatch("[0-9a-f]{16}", header) is not None, "Invalid generated source hash")
    return {
        "rattleos/kernel/tools/candidate_build.py": [
            (f'REVISION = "{PREVIOUS}"', f'REVISION = "{REVISION}"'),
            (f'PROFILE = "{OLD_PROFILE}"', f'PROFILE = "{PROFILE}"'),
            *[(f'"{n}": "{OLD_HASHES[n]}"', f'"{n}": "{hashes[n]}"') for n in OLD_HASHES],
        ],
        "rattleos/tools/migration-check.sh": [(f"revision={PREVIOUS}", f"revision={REVISION}")],
        "rattleos/tools/candidate-rfx.py": [(f"rattle {OLD_HEADER} object", f"rattle {header} object")],
        "rattleos/kernel/tools/target_model.py": [(f"rattle {OLD_HEADER} object", f"rattle {header} object")],
    }


def patch_archive(root, hashes, header):
    patch = []
    for rel, changes in substitutions(hashes, header).items():
        file = root/rel
        sha(file)
        before = file.read_text()
        after = before
        for old, new in changes:
            after = rewrite_once(after, old, new, rel)
        file.write_text(after)
        patch.extend(difflib.unified_diff(before.splitlines(True), after.splitlines(True),
                                         fromfile="baseline/"+rel, tofile="rehearsal/"+rel))
    return "".join(patch)


def extract_baseline(root):
    archive = root/"baseline.tar"
    run("git", "-C", OS, "archive", "--format=tar", f"--output={archive}", BASELINE, "rattleos")
    with tarfile.open(archive) as t:
        members = t.getmembers()
        for m in members:
            p = Path(m.name)
            need(p.parts and p.parts[0]=="rattleos" and not p.is_absolute()
                 and ".." not in p.parts and (m.isfile() or m.isdir()),
                 f"Unexpected archive path/type: {m.name}")
        t.extractall(root, members=members, filter="data")
    archive.unlink()


def rehearsal(repo):
    for name in TOOLS:
        need(shutil.which(name), f"Missing host command: {name}")
    hashes, header = identities(repo)
    outroot = OS/"rattleos/kernel/build"
    outroot.mkdir(parents=True, exist_ok=True)
    root = Path(tempfile.mkdtemp(prefix="toolchain-rehearsal-", dir=outroot))
    print(f"Read-only baseline: {BASELINE}\nRehearsal workspace: {root}", flush=True)
    record = {"baseline_os": BASELINE, "previous_upstream": PREVIOUS,
              "revision": REVISION, "toolchain_sha256": hashes,
              "compiler_source_hash": header, "profile": PROFILE,
              "stage4_stage5_equal": True, "status": "not-completed",
              "authorized": False, "qemu": "not-run"}
    summary = root/"qualification.json"
    def save():
        summary.write_text(json.dumps(record, indent=2)+"\n")
    save()
    try:
        extract_baseline(root)
        (root/"upstream-changes.txt").write_bytes(git(repo,"diff","--name-status",PREVIOUS,REVISION))
        # Only toolchain/format identity fields change. All expected proof
        # obligations, images, code digests, negative controls, model/dependency
        # pins, and the strict deny-all authorization stay fixed.
        (root/"identity-only.patch").write_text(patch_archive(root, hashes, header))
        kernel = root/"rattleos/kernel"
        log_run([sys.executable, "-E", "-B", kernel/"tools/candidate_build.py",
                 "--repo", repo, "--sys22"], root/"replay.log", cwd=kernel)
        evidence = list((kernel/"build").glob("sys22-kernel-*/out/evidence.json"))
        need(len(evidence)==1, "Expected one fresh kernel evidence report")
        result = json.loads(evidence[0].read_text())
        need(result["revision"]==REVISION and result["toolchain_sha256"]==hashes
             and result["profile"]==PROFILE and result["kernel_profile"]=="sys22-development-only"
             and result["migration"]=="passed" and result["schema_and_kernel_replay"]=="passed"
             and result["kernel_negative_proofs"]==24 and result["package_negative_tests"]==26
             and result["native_tests"]=="passed" and result["trusted_admission"] is False
             and result["qemu"]=="not-run", "Rehearsal evidence is incomplete or differs")
        record["kernel_evidence"] = str(evidence[0])
        record["kernel_evidence_sha256"] = sha(evidence[0])
        # Check candidate identity again after all proof-generation invocations.
        want, tag = identities(repo)
        need((want, tag)==(hashes, header), "Toolchain changed during rehearsal")
        record["status"] = "exact-baseline-compatibility-replayed"
    except (RuntimeError, OSError, ValueError, tarfile.TarError, subprocess.SubprocessError) as e:
        record["status"] = "blocked"
        record["reason"] = str(e)
        raise
    finally:
        save()
        print(f"Qualification summary: {summary}", flush=True)
        print(json.dumps(record, indent=2), flush=True)
    print("Rehearsal complete, no guest run or new admission authorization. Review before promotion.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["bootstrap", "rehearse"])
    parser.add_argument("--repo", type=Path, default=DEFAULT)
    a = parser.parse_args()
    repo = a.repo.expanduser().resolve()
    need(repo != OS and not repo.is_relative_to(OS)
         and repo != Path.home(), "Keep the candidate outside the OS checkout")
    if a.action == "bootstrap":
        bootstrap(repo)
    else:
        rehearsal(repo)


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, OSError, ValueError, tarfile.TarError, subprocess.SubprocessError) as e:
        raise SystemExit("Qualification blocked: "+str(e))
