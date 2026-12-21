#!/usr/bin/env python3
"""Build the development-only 0.0.8 kernel with fresh proof replay, never unchecked fallback."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

K = Path(__file__).resolve().parents[1]
TOOLS = K / "tools"
ARCH = K / "arch/x86_64"
TESTS = K / "tests"
RATTLE_HASH = "f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0"
ANTT_HASH = "d0c5009a2caf3a12c0257a93821281ee17e197efe77560d6b2658cbfbcccb6fe"
PKG_HASH = "c75c191ed4f72429ad49e3bb9c39d5c4b81ea92db7c28b6cf0bd667661dae046"
CHECKS = {
    "transition.bin": "fe526168303f0d4cdf5a4b0b9bda71fc2826796466df890ef47f1de429f20024",
    "pick.bin": "19604bce240bc453b14c7b3f09505b97c8a17d26af1d45fca7d2880506e1c6f5",
    "admit.bin": "10ad61514086ed1687c0e9bfdd3ae7f3ed195b7290cb58e9e32ccd47fc440c53",
    "reference.rpk": PKG_HASH,
}
INCLUDES = [f"-I{p}" for p in (K, K/"memory", K/"sched", K/"drivers", K/"admission")]
NATIVE_FLAGS = ["-O2", "-Wall", "-Wextra", "-Werror", "-ffreestanding", "-fno-builtin", "-fno-tree-loop-distribute-patterns",
                "-fno-stack-protector", "-fcf-protection=none", "-nostdlib", "-static", "-no-pie", "-Wl,-z,noexecstack"]
KERNEL_FLAGS = ["-c", "-O2", "-Wall", "-Wextra", "-Werror", "-ffreestanding", "-fno-builtin",
                "-fno-tree-loop-distribute-patterns", "-fno-pic", "-fno-pie", "-fno-stack-protector",
                "-fno-asynchronous-unwind-tables", "-fno-unwind-tables", "-fcf-protection=none",
                "-m64", "-mno-red-zone", "-mgeneral-regs-only"]


def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def check_hash(p, expected):
    if digest(p) != expected:
        raise RuntimeError(f"Unapproved input: {p}")
    print(f"[PASS] Pinned identity: {p.name}", flush=True)


def run(*args, cwd=None, timeout=900):
    subprocess.run([str(a) for a in args], cwd=cwd, timeout=timeout, check=True)


def py(name, *args, cwd=None):
    run(sys.executable, "-E", "-B", TOOLS/name, *args, cwd=cwd)


def sandbox_command(bwrap, tools, repo, src, out):
    return ["nice", "-n", "10", bwrap, "--unshare-all", "--die-with-parent", "--new-session", "--clearenv",
            "--cap-drop", "ALL", "--ro-bind", str(tools), "/tool", "--ro-bind", str(src), "/probe",
            "--ro-bind", str(repo), "/src", "--bind", str(out), "/out", "--proc", "/proc", "--dev", "/dev",
            "--tmpfs", "/tmp", "--setenv", "HOME", "/tmp", "--chdir", "/tmp", "--"]


def prove(box, inputs, crate, name, out):
    if not (inputs/"main.rt").is_file() or not (inputs/"Lib.antt").is_file():
        raise RuntimeError(f"Missing proof sources for {crate}")
    logic = [arg for row in (out/"logic.args").read_text().splitlines() for arg in ("--logic", row)]
    opts = ["--threads", "2", "--crate-name", crate, "--logic-hashes", "/out/logic.hashes", *logic]
    print(f"Replaying {crate} theorem and compiling checked verdict...", flush=True)
    run(*box, "/tool/rattle", "theorem", *opts, "--output", f"/out/{name}.theorem",
        "--antt", "Lib.antt=/probe/Lib.antt", "/probe/main.rt")
    run(*box, "/tool/rattle", "verdict", "--fuel", "0", *opts, "--output", f"/out/{name}-linux",
        "--table-space", "1048576", "--stack-size", "1048576", f"/out/{name}.theorem")
    run(*box, f"/out/{name}-linux")


def build_reference(sandbox, repo, tools, bwrap, out, reference):
    check_hash(TOOLS/"rpk.py", "eeb38646b902c37d5da238f926688c351de8458dd4c402935eb4798e45948cd6")
    # An existing package is only an input: it is independently replayed below.
    if reference.exists():
        check_hash(reference, PKG_HASH)
        shutil.copyfile(reference, out/"reference.rpk")
    else:
        print("Reference package absent: reconstructing it from tracked RCS-1 sources", flush=True)
        import rpk
        src = K/"admission/reference"
        paths = {"standard": src/"RCS-1.md", "source": src/"main.rt", "proof": src/"Lib.antt",
                 "schema-project": src/"schema/antt-project.json", "schema": src/"schema/src/Lib.antt",
                 "logic-args": out/"logic.args", "logic-hashes": out/"logic.hashes"}
        sections = {}
        for name, p in paths.items():
            check_hash(p, rpk.PINNED_INPUTS[name])
            sections[name] = p.read_bytes()
        box = sandbox_command(bwrap, tools, repo, src, out)
        prove(box, src, "rcscore", "contracts", out)
        sections["theorem"] = (out/"contracts.theorem").read_bytes()
        sections["executable"] = (out/"contracts-linux").read_bytes()
        raw = rpk.pack(sections)
        rpk.parse(raw)
        (out/"reference.rpk").write_bytes(raw)
    check_hash(out/"reference.rpk", PKG_HASH)
    py("rpk.py", "verify", out/"reference.rpk", "--sandbox", sandbox, "--repo", repo, "--bwrap", bwrap)
    check_hash(out/"reference.rpk", PKG_HASH)


def build_fixture(out):
    # A raw Linux ELF is embedded exclusively as a DENY control; never executed by guest.
    run("gcc", "-O2", "-Wall", "-Wextra", "-Werror", "-ffreestanding", "-fno-builtin", "-fno-stack-protector",
        "-fcf-protection=none", "-fno-asynchronous-unwind-tables", "-fno-unwind-tables", "-m64", "-mno-red-zone",
        "-mgeneral-regs-only", "-nostdlib", "-static", "-no-pie",
        "-Wl,-Ttext-segment=0x40000000,-z,max-page-size=4096,-z,separate-code,-z,noexecstack,--build-id=none",
        TESTS/"fixtures/hello.c", TESTS/"fixtures/linux-start.S", "-o", "hello.elf", cwd=out)


def build_native_tests(out, gate_source=None):
    for a, obj, c, exe in [
        ("allocator_native.S", "allocator-native.o", "allocator_test.c", "allocator-test"),
        ("scheduler_native.S", "scheduler-native.o", "scheduler_test.c", "scheduler-test"),
        ("gate_native.S", "gate-native.o", "gate_test.c", "gate-test"),
    ]:
        run("as", "--64", gate_source if a == "gate_native.S" and gate_source is not None else TESTS/a, "-o", obj, cwd=out)
        run("gcc", *NATIVE_FLAGS, *INCLUDES, f"-I{out}", TESTS/c, TESTS/"start.S", obj, "-o", exe, cwd=out)
    run("as", "--64", "-I", ARCH, TESTS/"iret_test.S", "-o", "iret-test.o", cwd=out)
    run("ld", "-m", "elf_x86_64", "-static", "-o", "iret-test", "iret-test.o", cwd=out)


def link_kernel(out):
    # Internal build stage; top-level build invokes it only after proof replay.
    # This check alone is artifact identity, not proof verification.
    for name, want in CHECKS.items():
        check_hash(out/name, want)
    py("prepare_package.py", out/"reference.rpk", out/"package_id.h")
    link_checked_payloads(out)


def link_checked_payloads(out, kernel_source=None, extra_objects=(), boot_source=None, boot_includes=(), linker_source=None):
    # Both profiles must independently validate their package and exact leaf bytes first.
    run("as", "--64", "-I", ARCH, "-I", K/"admission",
        *[arg for folder in boot_includes for arg in ("-I", folder)],
        boot_source or ARCH/"boot.S", "-o", "boot.o", cwd=out)
    run("gcc", *KERNEL_FLAGS, *INCLUDES, f"-I{out}", kernel_source or K/"kernel.c", "-o", "kernel.o", cwd=out)
    run("ld", "-m", "elf_x86_64", "-T", linker_source or ARCH/"linker.ld", "-o", "kernel64.elf", "boot.o", "kernel.o", *extra_objects, cwd=out)
    run("objcopy", "-O", "elf32-i386", "kernel64.elf", "kernel.elf", cwd=out)
    for script in ("export_allocator.py", "export_scheduler.py", "export_gate.py"):
        py(script, "verify", out/"kernel.elf")
    py("verify_load.py", out/"kernel64.elf", out/"kernel.elf")
    py("verify_image.py", out/"kernel.elf")


def qemu(image,machine="q35",extra_args=()):
    if digest(image) != (image.parent/"kernel.sha256").read_text().strip():
        raise RuntimeError("Image changed after build")
    accel = os.environ.get("RATTLEOS_ACCEL", "auto")
    if accel == "auto":
        accel = "kvm" if os.access("/dev/kvm", os.R_OK | os.W_OK) else "tcg"
    if accel not in ("kvm", "tcg"):
        raise RuntimeError("RATTLEOS_ACCEL must be auto, kvm, or tcg")
    cmd = ["qemu-system-x86_64", "-machine", machine, "-accel", accel, "-cpu", "host" if accel == "kvm" else "max",
           "-smp", "1", "-m", "64M", "-kernel", str(image), "-nic", "none", "-no-reboot", "-nographic",
           "-device", "isa-debug-exit,iobase=0xf4,iosize=0x04", *extra_args]
    result = subprocess.run(cmd)
    if result.returncode != 33:
        raise RuntimeError(f"QEMU exited without normal guest success code: {result.returncode}")
    print("[PASS] Guest shutdown through success port.")


def main():
    if not __debug__:
        raise RuntimeError("Python assertions must be enabled")
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--run", action="store_true", help="build with proofs, then boot offline QEMU")
    a = p.parse_args()
    sandbox = Path(os.environ.get("RATTLE_SANDBOX", Path.home()/"src/rattle-sandbox")).resolve()
    repo = Path(os.environ.get("RATTLE_REPO", Path.home()/"src/rattle")).resolve()
    tools = sandbox/"rattle-x86_64-unknown-linux-musl"
    ref = Path(os.environ.get("RATTLEOS_REFERENCE_PACKAGE", Path(os.environ.get("RATTLEOS_DIR", Path.home()/"src/rattleos-lab"))/"packages/resource-reference.rpk")).resolve()
    bwrap = os.environ.get("BWRAP", "bwrap")
    commands = ["gcc", "as", "ld", "objcopy", "nice", bwrap] + (["qemu-system-x86_64"] if a.run else [])
    for cmd in commands:
        if not shutil.which(cmd):
            raise RuntimeError(f"Missing host command: {cmd}")
    check_hash(tools/"rattle", RATTLE_HASH)
    check_hash(tools/"antt", ANTT_HASH)
    outroot = K/"build"
    outroot.mkdir(exist_ok=True)
    work = Path(tempfile.mkdtemp(prefix="kernel-", dir=outroot))
    out = work/"out"
    out.mkdir()
    print(f"Build workspace: {work}", flush=True)
    run(sys.executable, "-E", "-B", K.parent/"tools/logic-setup.py", repo, out)
    check_hash(out/"logic.args", "491338c86cd94e6d0281df77dcde5a178142684b1954b6b163bc8a1470a5023c")
    check_hash(out/"logic.hashes", "7687711a4d6877d1e9086934145c6e92cda9b10fcd5c7fcdbdb13c5b9ca1f985")
    build_reference(sandbox, repo, tools, bwrap, out, ref)
    for folder, crate, name, exporter, leaf in (
        ("memory", "pagecore", "page", "export_allocator.py", "transition.bin"),
        ("sched", "schedcore", "sched", "export_scheduler.py", "pick.bin"),
        ("admission", "gatecore", "gate", "export_gate.py", "admit.bin"),
    ):
        src = K/folder/"proof"
        prove(sandbox_command(bwrap, tools, repo, src, out), src, crate, name, out)
        py(exporter, "extract", out/f"{name}-linux", out/leaf)
    build_fixture(out)
    link_kernel(out)
    build_native_tests(out)
    box = sandbox_command(bwrap, tools, repo, K, out)
    for name in ("allocator-test", "scheduler-test", "gate-test", "iret-test"):
        run(*box, f"/out/{name}")
        print(f"[PASS] {name}", flush=True)
    # Completion evidence is written only after every required check passed.
    evidence = {p.name: digest(p) for p in sorted(out.iterdir()) if p.is_file() and p.name.endswith((".theorem", ".bin", ".rpk", ".elf", "-linux"))}
    (out/"evidence.json").write_text(json.dumps({"profile":"0.0.8-development-only", "proof_replay":"passed", "native_tests":"passed", "qemu":"not-run-during-build", "toolchain_sha256":{"rattle": RATTLE_HASH, "antt": ANTT_HASH}, "logic_sha256":{"args":digest(out/"logic.args"),"hashes":digest(out/"logic.hashes")}, "artifacts_sha256":evidence}, indent=2)+"\n")
    (out/"kernel.sha256").write_text(digest(out/"kernel.elf")+"\n")
    print(f"Built development image: {out/'kernel.elf'}", flush=True)
    if a.run:
        qemu(out/"kernel.elf")


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, OSError, subprocess.CalledProcessError, subprocess.TimeoutExpired) as e:
        print(f"ERROR: {e}", file=sys.stderr)
        sys.exit(1)
