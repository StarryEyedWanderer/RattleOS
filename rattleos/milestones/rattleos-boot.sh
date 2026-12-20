#!/usr/bin/env bash
# RattleOS 0.0.1 prototype: RAM-only Linux/BusyBox guest, no network or disk.
# Install on openSUSE: sudo zypper install --no-recommends qemu-x86 busybox-static
set -euo pipefail
mode="${1:-}"
if [[ -n "$mode" && "$mode" != "--build-only" && "$mode" != "--boot-only" ]]; then
    echo "Usage: bash $0 [--build-only|--boot-only]" >&2
    exit 2
fi
repo="${RATTLE_SANDBOX:-$HOME/src/rattle-sandbox}"
project="${RATTLEOS_DIR:-$HOME/src/rattleos-lab}"
mkdir -p "$project"
project="$(cd "$project" && pwd)"

if [[ "$mode" != "--boot-only" ]]; then
    bb="${BUSYBOX_STATIC:-}"
    if [[ -z "$bb" ]]; then
        for candidate in "$(command -v busybox-static || true)" /usr/bin/busybox-static /usr/libexec/busybox-static; do
            if [[ -n "$candidate" && -x "$candidate" ]]; then bb="$candidate"; break; fi
        done
    fi
    if [[ -z "$bb" ]] && command -v rpm >/dev/null; then
        while IFS= read -r candidate; do
            if [[ -f "$candidate" && -x "$candidate" ]] && file -bL "$candidate" | grep -q 'ELF.*x86-64'; then
                bb="$candidate"; break
            fi
        done < <(rpm -ql busybox-static 2>/dev/null || true)
    fi
    if [[ -z "$bb" || ! -x "$bb" ]]; then
        echo "Static BusyBox not found. Install busybox-static or set BUSYBOX_STATIC to its executable." >&2
        exit 1
    fi

    demo="${RATTLEOS_DEMO:-$repo/output/verified/demo}"
    bench="${RATTLEOS_BENCH:-$repo/output/allocator-bench/bench-verified}"
    for binary in "$bb" "$demo" "$bench"; do
        [[ -f "$binary" && -x "$binary" ]] || { echo "Missing executable: $binary" >&2; exit 1; }
        description="$(file -bL "$binary")"
        [[ "$description" == *ELF* && "$description" == *x86-64* ]] || { echo "Not an x86-64 ELF: $binary" >&2; exit 1; }
        if readelf -l "$binary" | grep 'INTERP' >/dev/null || readelf -d "$binary" 2>/dev/null | grep 'NEEDED' >/dev/null; then
            echo "Not self-contained (requires dynamic libraries): $binary" >&2
            exit 1
        fi
    done
    echo "BusyBox: $bb"
    echo "Building initramfs (no root required)..."
    python3 - "$project/rattleos-initramfs.cpio.gz" "$bb" "$demo" "$bench" <<'PACK'
from pathlib import Path
import gzip
import hashlib
import stat
import sys

out, busybox, demo, bench = map(Path, sys.argv[1:])
files = {
    "bin/busybox": busybox.read_bytes(),
    "rattle/demo": demo.read_bytes(),
    "rattle/allocator-bench": bench.read_bytes(),
}
manifest = "".join(f"{hashlib.sha256(data).hexdigest()}  /{name}\n"
                   for name, data in files.items() if name.startswith("rattle/"))
init = b"""#!/bin/busybox sh
export PATH=/bin
export PS1='rattleos# '
/bin/busybox mount -t proc proc /proc
/bin/busybox mount -t sysfs sysfs /sys
/bin/busybox mount -t devtmpfs devtmpfs /dev 2>/dev/null || :
/bin/busybox hostname rattleos 2>/dev/null || :
printf '\\n====================================\\n'
printf ' RattleOS 0.0.1 - Linux-backed lab\\n'
printf ' RAM-only guest | offline\\n'
printf '====================================\\n\\n'
printf 'Kernel: '
/bin/busybox uname -r
printf '\\nChecking included Rattle executables...\\n'
if /bin/busybox sha256sum -c /etc/rattle.sha256; then
    /rattle/demo
    status=$?
    if [ "$status" -eq 0 ]; then
        printf '[PASS] Verified Rattle demo (exit 0)\\n'
    else
        printf '[FAIL] Demo exit status: %s\\n' "$status"
    fi
    printf 'Running verified allocator (100 million requests)...\\n'
    /rattle/allocator-bench
    status=$?
    if [ "$status" -eq 68 ]; then
        printf '[PASS] Verified Rattle allocator (checksum 68)\\n'
    else
        printf '[FAIL] Allocator exit status: %s\\n' "$status"
    fi
else
    printf '[FAIL] Binary integrity check failed. Skipping execution.\\n'
fi
printf '\\nType ls /rattle, uname -a, free, ps, or poweroff -f.\\n'
printf 'This shell runs entirely inside the VM. Changes disappear at shutdown.\\n'
while :; do
    if /bin/busybox --list | /bin/busybox grep -qx setsid && /bin/busybox --list | /bin/busybox grep -qx cttyhack; then
        /bin/busybox setsid /bin/busybox cttyhack /bin/busybox sh -i
    else
        /bin/busybox sh -i
    fi
    printf '\\nShell exited; restarting. Use poweroff -f to shut down.\\n'
done
"""
# Linux initramfs "newc" archive writer. Device node metadata lives only in the archive.
archive = bytearray()
ino = 0
def pad():
    archive.extend(b"\x00" * (-len(archive) % 4))
def add(name, mode, data=b"", rmajor=0, rminor=0):
    global ino
    ino += 1
    name_bytes = name.encode("ascii") + b"\x00"
    fields = (ino, mode, 0, 0, 2 if stat.S_ISDIR(mode) else 1, 0,
              len(data), 0, 0, rmajor, rminor, len(name_bytes), 0)
    archive.extend(b"070701" + b"".join(f"{v:08x}".encode("ascii") for v in fields))
    archive.extend(name_bytes)
    pad()
    archive.extend(data)
    pad()

for name in ("bin", "sbin", "dev", "proc", "sys", "tmp", "etc", "rattle", "root"):
    add(name, stat.S_IFDIR | (0o1777 if name == "tmp" else 0o755))
for name, data in files.items():
    add(name, stat.S_IFREG | 0o755, data)
add("init", stat.S_IFREG | 0o755, init)
add("etc/issue", stat.S_IFREG | 0o644, b"RattleOS 0.0.1 - Linux-backed experimental lab\n")
add("etc/rattle.sha256", stat.S_IFREG | 0o644, manifest.encode("ascii"))
add("etc/passwd", stat.S_IFREG | 0o644, b"root:x:0:0:root:/root:/bin/sh\n")
add("etc/group", stat.S_IFREG | 0o644, b"root:x:0:\n")
# A serial console is present before /init mounts devtmpfs.
for name, major, minor, perm in (
    ("console", 5, 1, 0o600), ("null", 1, 3, 0o666),
    ("tty", 5, 0, 0o666), ("ttyS0", 4, 64, 0o600),
    ("zero", 1, 5, 0o666), ("urandom", 1, 9, 0o666),
):
    add("dev/" + name, stat.S_IFCHR | perm, b"", major, minor)
for name in ("sh", "ash", "ls", "cat", "echo", "printf", "uname", "mount", "umount",
             "ps", "free", "df", "dmesg", "poweroff", "reboot", "uptime", "clear",
             "hexdump", "sha256sum", "sleep", "mkdir", "pwd", "head", "tail",
             "grep", "vi", "date", "top", "which", "stat", "wc", "touch", "rm"):
    add("bin/" + name, stat.S_IFLNK | 0o777, b"busybox")
add("TRAILER!!!", 0)
# Deterministic gzip archive for reproducible initramfs construction.
temp = out.with_suffix(out.suffix + ".tmp")
with temp.open("wb") as raw:
    with gzip.GzipFile(filename="", fileobj=raw, mode="wb", mtime=0) as f:
        f.write(archive)
temp.replace(out)
print(f"Created {out} ({out.stat().st_size:,} bytes compressed)")
print(f"SHA-256: {hashlib.sha256(out.read_bytes()).hexdigest()}")
PACK
fi

[[ "$mode" == "--build-only" ]] && exit 0

command -v qemu-system-x86_64 >/dev/null || { echo "Install qemu-x86 first." >&2; exit 1; }
kernel="${RATTLEOS_KERNEL:-/boot/vmlinuz-$(uname -r)}"
[[ -f "$kernel" ]] || { echo "Kernel image not found: $kernel. Set RATTLEOS_KERNEL to an x86-64 Linux bzImage." >&2; exit 1; }
[[ -f "$project/rattleos-initramfs.cpio.gz" ]] || { echo "Build initramfs first." >&2; exit 1; }

# Only read the existing host kernel; never modify /boot or host boot configuration.
kernel_copy="$project/vmlinuz"
if [[ -r "$kernel" ]]; then
    cp -- "$kernel" "$kernel_copy.tmp"
else
    echo "Reading the protected kernel image (sudo is for this copy only)."
    sudo cat -- "$kernel" > "$kernel_copy.tmp"
fi
mv -- "$kernel_copy.tmp" "$kernel_copy"

accel="${RATTLEOS_ACCEL:-auto}"
if [[ "$accel" == auto ]]; then
    if [[ -r /dev/kvm && -w /dev/kvm ]]; then accel=kvm; else accel=tcg; fi
fi
case "$accel" in
    kvm) cpu=host ;;
    tcg) cpu=max ;;
    *) echo "RATTLEOS_ACCEL must be auto, kvm, or tcg." >&2; exit 1 ;;
esac

echo "Booting a 512 MiB, single-vCPU guest ($accel); no disk and no network."
echo "Shutdown: poweroff -f in the guest; QEMU exit shortcut: Ctrl-a then x."
exec qemu-system-x86_64 -machine q35 -accel "$accel" -cpu "$cpu" -smp 1 -m 512M \
    -kernel "$kernel_copy" -initrd "$project/rattleos-initramfs.cpio.gz" \
    -append 'console=ttyS0,115200 rdinit=/init quiet loglevel=3' \
    -nic none -no-reboot -nographic
