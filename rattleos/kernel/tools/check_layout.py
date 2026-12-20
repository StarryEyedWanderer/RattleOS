#!/usr/bin/env python3
"""Regression check: reconstruct the historical milestone 12 C and assembly from modules."""
from pathlib import Path
import hashlib
import re
import rpk

K = Path(__file__).resolve().parents[1]
M = K.parent/"milestones"


def extract(script, name):
    raw = (M/script).read_bytes()
    pattern = rb'(?m)^\s*cat > "\$src/'+re.escape(name.encode())+rb'" <<\x27([^\x27]+)\x27\n'
    match = re.search(pattern, raw)
    if not match:
        raise SystemExit(f"Missing historical source: {script}/{name}")
    end = raw.index(b'\n'+match.group(1)+b'\n', match.end())
    return raw[match.end():end+1]


def require(a, b, label):
    if a != b:
        raise SystemExit(f"FAIL: {label} differs from historical source")
    print(f"[PASS] {label}")


def c_expand(path, runtime=False):
    out = []
    for line in (K/path).read_bytes().splitlines(keepends=True):
        m = re.fullmatch(rb'#include "([^"]+)"\n', line)
        if m:
            name = m.group(1).decode()
            if name == "userspace/runtime.inc" and not runtime:
                line = b'#include "user_runtime.h"\n'
            elif name.endswith(".inc"):
                line = c_expand(name, runtime)
            elif name in ("memory/allocator.h","sched/scheduler.h","drivers/serial_ring.h"):
                line = f'#include "{Path(name).name}"\n'.encode()
        out.append(line)
    return b"".join(out)


def asm_expand():
    src = (K/"arch/x86_64/boot.S").read_bytes().splitlines(keepends=True)
    out = []
    for line in src:
        m = re.fullmatch(rb'    \.include "([^"]+)"\n', line)
        if m and m.group(1) not in (b"restore.inc", b"payloads.inc"):
            line = (K/"arch/x86_64"/m.group(1).decode()).read_bytes()
        out.append(line)
    return b"".join(out)


require(c_expand("kernel.c"), extract("rattleos-admission.sh","kernel.c"), "Original monolithic C reconstructed exactly")
require(c_expand("userspace/runtime.inc", True), extract("rattleos-admission.sh","user_runtime.h"), "Original userspace runtime reconstructed exactly")
require(asm_expand(), extract("rattleos-admission.sh","boot.S"), "Original assembly reconstructed exactly")
for script, folder, files in [
    ("rattleos-kernel.sh","memory/proof",("main.rt","Lib.antt")),
    ("rattleos-scheduler.sh","sched/proof",("main.rt","Lib.antt")),
    ("rattleos-admission.sh","admission/proof",("main.rt","Lib.antt")),
]:
    for name in files:
        require((K/folder/name).read_bytes(), extract(script,name), folder+"/"+name)
for name, dest in [
    ("allocator.h","memory/allocator.h"),("scheduler.h","sched/scheduler.h"),("serial_ring.h","drivers/serial_ring.h"),
    ("boot.ld","arch/x86_64/linker.ld"),("restore.inc","arch/x86_64/restore.inc"),
    ("export_allocator.py","tools/export_allocator.py"),("export_scheduler.py","tools/export_scheduler.py"),
    ("verify_load.py","tools/verify_load.py")
]:
    require((K/dest).read_bytes(), extract("rattleos-abi.sh",name), dest)
for name, dest in [
    ("sha256.h","admission/sha256.h"),("gate_identity.h","admission/gate_identity.h"),
    ("prepare_package.py","tools/prepare_package.py"),("export_gate.py","tools/export_gate.py"),
    ("verify_image.py","tools/verify_image.py"),("payloads.inc","admission/payloads.inc"),
    ("native.S","tests/gate_native.S"),("native-test.c","tests/gate_test.c"),("start.S","tests/start.S")
]:
    require((K/dest).read_bytes(), extract("rattleos-admission.sh",name), dest)
for name,dest in [
    ("native-leaf.S","tests/allocator_native.S"),("native-test.c","tests/allocator_test.c"),
    ("native-pick.S","tests/scheduler_native.S"),("scheduler-test.c","tests/scheduler_test.c"),
    ("native-iret.S","tests/iret_test.S")
]:
    require((K/dest).read_bytes(), extract("rattleos-scheduler.sh",name), dest)
for name in ("hello.c","linux-start.S"):
    require((K/"tests/fixtures"/name).read_bytes(), extract("rattleos-abi.sh",name), name)
require((K/"tools/rpk.py").read_bytes(), extract("rattleos-packages.sh","rpk.py"), "RPK verifier")
for name, path in {
    "standard": "RCS-1.md",
    "source": "main.rt",
    "proof": "Lib.antt",
    "schema-project": "schema/antt-project.json",
    "schema": "schema/src/Lib.antt",
}.items():
    require(hashlib.sha256((K/"admission/reference"/path).read_bytes()).hexdigest(),
            rpk.PINNED_INPUTS[name], "RCS-1 reference " + name)
for path in (K/"tools").glob("*.py"):
    compile(path.read_bytes(), str(path), "exec")
print("[PASS] Kernel Python tool syntax")
print("STATIC HISTORICAL EQUIVALENCE ONLY: no proof replay or guest execution.")
