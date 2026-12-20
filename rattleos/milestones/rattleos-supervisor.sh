#!/usr/bin/env bash
# RattleOS 0.0.2: upgrade the existing offline VM with a verified admission policy.
# No host root privileges, kernel changes, or network access required.
set -euo pipefail
mode="${1:-}"
case "$mode" in ""|--build-only|--boot-only) ;; *) echo "Usage: bash $0 [--build-only|--boot-only]" >&2; exit 2 ;; esac
sandbox="${RATTLE_SANDBOX:-$HOME/src/rattle-sandbox}"
repo="${RATTLE_REPO:-$HOME/src/rattle}"
lab="${RATTLEOS_DIR:-$HOME/src/rattleos-lab}"
src="$sandbox/experiment/supervisor"
out="$sandbox/output/supervisor"
tools="$sandbox/rattle-x86_64-unknown-linux-musl"
bench="$sandbox/output/allocator-bench"
bwrap_bin="${BWRAP:-bwrap}"
fail() { echo "ERROR: $*" >&2; exit 1; }
if [[ "$mode" != "--build-only" ]]; then
    command -v qemu-system-x86_64 >/dev/null || fail "Missing QEMU."
    [[ -r "$lab/vmlinuz" ]] || fail "Missing $lab/vmlinuz. Boot RattleOS 0.0.1 first."
fi
if [[ "$mode" != "--boot-only" ]]; then
    for cmd in gcc python3 "$bwrap_bin" nice; do
        command -v "$cmd" >/dev/null || fail "Missing $cmd."
    done
    [[ -x "$tools/rattle" ]] || fail "Missing downloaded Rattle compiler: $tools/rattle"
    [[ -d "$repo/rattle/build/call-table/src" ]] || fail "Missing Rattle call table."
    for f in "$bench/bench.theorem" "$bench/logic.args" "$bench/logic.hashes" "$lab/rattleos-initramfs.cpio.gz"; do
        [[ -r "$f" ]] || fail "Missing $f. Complete the previous benchmark and boot first."
    done
    mkdir -p "$src" "$out"
    cp "$bench/logic.args" "$bench/logic.hashes" "$bench/bench.theorem" "$out/"
    echo "Building RattleOS 0.0.2 supervisor."
    cat > "$src/main.rt" <<'RATTLE_SOURCE'
// Policy: role 1 may request up to 32 MiB out of the remaining 64 MiB pool.
// A zero grant denies admission; nonzero grants must exactly match the request.
#[total]
fn grant(role: u8, want: u8, left: u8) -> u8
    ensures quota { result ≤ 32 }
    ensures pool { result ≤ left }
    ensures exact { (result ≡ 0) ⊎ (result ≡ want) }
    ensures role_ok { (result ≡ 0) ⊎ (role ≡ 1) }
    ensures complete { ((role ≡ 1) × (want ≤ 32) × (want ≤ left)) → result ≡ want }
{
    if role != 1 { return 0; }
    if want > 32 { return 0; }
    if want > left { return 0; }
    want
}

fn main() -> u8 {
    let pool = 64u8;
    let a = grant(1, 32, pool);
    let pool = pool - a;
    let b = grant(1, 96, pool);
    let pool = pool - b;
    let c = grant(0, 8, pool);
    let pool = pool - c;
    let d = grant(1, 16, pool);
    let pool = pool - d;
    let e = grant(1, 24, pool);
    let _left = pool - e;

    let ma = if a > 0 { 1u8 } else { 0u8 };
    let mb = if b > 0 { 2u8 } else { 0u8 };
    let mc = if c > 0 { 4u8 } else { 0u8 };
    let md = if d > 0 { 8u8 } else { 0u8 };
    let me = if e > 0 { 16u8 } else { 0u8 };
    ma | mb | mc | md | me
}
RATTLE_SOURCE
    cat > "$src/Lib.antt" <<'RATTLE_SOURCE'
from RattleGenerated.Prelude use ThisTarget
mod proofs ⦃this_target : ThisTarget⦄ where
use Rattle.supervisor.crate.needs as needs

pub grant {𝓁} : needs.grant-needs {𝓁}
grant = record {
  returns-then-role-ne1-clause-quota = λ known. grind_qf;
  returns-then-role-ne1-clause-pool = λ known. grind_qf;
  returns-then-role-ne1-clause-exact = λ known. grind_qf;
  returns-then-role-ne1-clause-role_ok = λ known. grind_qf;
  returns-then-role-ne1-clause-complete = λ known. λ allowed. grind_qf;
  returns-then-want-gt32-clause-quota = λ known. grind_qf;
  returns-then-want-gt32-clause-pool = λ known. grind_qf;
  returns-then-want-gt32-clause-exact = λ known. grind_qf;
  returns-then-want-gt32-clause-role_ok = λ known. grind_qf;
  returns-then-want-gt32-clause-complete = λ known. λ allowed. grind_qf;
  returns-then-want-left-clause-quota = λ known. grind_qf;
  returns-then-want-left-clause-pool = λ known. grind_qf;
  returns-then-want-left-clause-exact = λ known. grind_qf;
  returns-then-want-left-clause-role_ok = λ known. grind_qf;
  returns-then-want-left-clause-complete = λ known. λ allowed. grind_qf;
  returns-clause-quota = λ known. grind_qf;
  returns-clause-pool = λ known. grind_qf;
  returns-clause-exact = λ known. grind_qf;
  returns-clause-role_ok = λ known. grind_qf;
  returns-clause-complete = λ known. λ allowed. grind_qf;
}

pub main {𝓁} : needs.main-needs {𝓁}
main = record {
  overflow_sub-pool = λ known. grind_qf;
  overflow_sub-pool-2 = λ known. grind_qf;
  overflow_sub-pool-3 = λ known. grind_qf;
  overflow_sub-pool-4 = λ known. grind_qf;
  overflow_sub-_left = λ known. grind_qf;
}
RATTLE_SOURCE
    cat > "$src/sys.h" <<'RATTLE_SOURCE'
// x86-64 Linux syscall interface, limited to the calls used by the lab.
typedef unsigned long u64;
static inline long sc(long n, long a, long b, long c, long d, long e, long f) {
    register long r10 __asm__("r10") = d;
    register long r8 __asm__("r8") = e;
    register long r9 __asm__("r9") = f;
    long result;
    __asm__ volatile("syscall" : "=a"(result)
        : "a"(n), "D"(a), "S"(b), "d"(c), "r"(r10), "r"(r8), "r"(r9)
        : "rcx", "r11", "memory");
    return result;
}
static inline long call(long n,long a,long b,long c) { return sc(n,a,b,c,0,0,0); }
static inline void say(const char *s) {
    u64 n=0; while(s[n]) ++n;
    call(1,1,(long)s,n);
}
struct limits { u64 soft, hard; };
static inline int eq(const char *a,const char *b) {
    while (*a && *a==*b) { ++a; ++b; }
    return *a==*b;
}
RATTLE_SOURCE
    cat > "$src/start.S" <<'RATTLE_SOURCE'
.text
.global _start
.type _start, @function
_start:
    xor %ebp, %ebp
    mov (%rsp), %rdi
    lea 8(%rsp), %rsi
    andq $-16, %rsp
    call main
    mov %eax, %edi
    mov $60, %eax
    syscall
    ud2
.section .note.GNU-stack,"",@progbits
RATTLE_SOURCE
    cat > "$src/launcher.c" <<'RATTLE_SOURCE'
#include "sys.h"
// Trusted adapter: set hard and soft limits, drop root, and exec only a lab worker.
int main(long argc, char **argv) {
    if (argc != 3) return 125;
    u64 mib=0;
    const char *p=argv[1];
    if (!*p) return 125;
    while (*p) {
        if (*p<'0' || *p>'9' || mib>32) return 125;
        mib=mib*10+(u64)(*p++-'0');
    }
    if (mib==0 || mib>32) return 125;
    if (!eq(argv[2],"/rattle/worker") && !eq(argv[2],"/rattle/limit-probe")) return 125;
    struct limits as={mib*1048576UL,mib*1048576UL}, stack={1048576UL,1048576UL};
    if (call(160,9,(long)&as,0)<0 || call(160,3,(long)&stack,0)<0) {
        say("[FAIL] setrlimit\n"); return 125;
    }
    if (sc(157,38,1,0,0,0,0)<0) { say("[FAIL] no_new_privs\n"); return 125; }
    if (call(107,0,0,0)==0) {
        if (call(116,0,0,0)<0 || call(106,65534,0,0)<0 || call(105,65534,0,0)<0) {
            say("[FAIL] cannot drop root\n"); return 125;
        }
    }
    if (call(107,0,0,0)<=0 || call(108,0,0,0)<=0) {
        say("[FAIL] worker still privileged\n"); return 125;
    }
    char *const env[]={"PATH=/bin",0};
    call(59,(long)argv[2],(long)&argv[2],(long)env);
    say("[FAIL] execve\n");
    return 125;
}
RATTLE_SOURCE
    cat > "$src/limit-probe.c" <<'RATTLE_SOURCE'
#include "sys.h"
// Request unmapped virtual address space only: no physical-memory stress.
int main(void) {
    struct limits as;
    if (call(97,9,(long)&as,0)<0 || as.soft!=16UL*1048576 || as.hard!=as.soft) {
        say("[FAIL] expected 16 MiB hard and soft address-space limit\n"); return 11;
    }
    if (call(107,0,0,0)<=0 || call(108,0,0,0)<=0) {
        say("[FAIL] probe is privileged\n"); return 12;
    }
    say("[PASS] unprivileged worker; hard and soft address-space cap = 16 MiB\n");
    long a=sc(9,0,1048576,0,0x22,-1,0);
    if (a<0 && a>=-4095) { say("[FAIL] 1 MiB mapping failed\n"); return 13; }
    call(11,a,1048576,0);
    say("[PASS] Linux allowed 1 MiB mapping\n");
    long b=sc(9,0,64UL*1048576,0,0x22,-1,0);
    if (b!=-12) {
        if (!(b<0 && b>=-4095)) call(11,b,64UL*1048576,0);
        say("[FAIL] 64 MiB mapping did not return ENOMEM\n"); return 14;
    }
    say("[PASS] Linux denied 64 MiB mapping (ENOMEM)\n");
    return 0;
}
RATTLE_SOURCE
    cat > "$src/supervisor" <<'RATTLE_SOURCE'
#!/bin/busybox sh
# Linux orchestration, not part of the Rattle theorem.
export PATH=/bin
umask 077
log=/run/rattle-supervisor.log
if [ "${1:-start}" = status ]; then
    if [ -f "$log" ]; then cat "$log"; else echo "No supervisor run recorded."; fi
    exit 0
fi
if [ "${1:-start}" != start ]; then
    echo "Usage: supervisor [start|status]" >&2
    exit 2
fi
if ! mkdir /run/rattle-supervisor.lock 2>/dev/null; then
    echo "[FAIL] supervisor already running (or cannot create lock)" >&2
    exit 1
fi
trap '/bin/busybox rmdir /run/rattle-supervisor.lock' EXIT
: > "$log" || exit 1
event() {
    printf '%s\n' "$*"
    printf '%s\n' "$*" >> "$log"
}
event '--- RattleOS supervisor: policy v1 ---'
if ! sha256sum -c /etc/rattle-policy.sha256; then
    event '[FAIL] policy or worker integrity check'
    exit 1
fi
/rattle/policy
mask=$?
event "policy mask=$mask (64 MiB reservation pool; 32 MiB per job)"
# This fixed fixture has an expected plan. Abort if it makes any other decision.
if [ "$mask" -ne 9 ]; then
    event '[FAIL] unexpected admission plan; no jobs launched'
    exit 1
fi

# Log authorization decisions for all five requests. Launch only admitted jobs.
admit() {
    name=$1
    bit=$2
    wanted=$3
    role=$4
    if [ "$((mask & bit))" -eq 0 ]; then
        event "[DENY] $name request=${wanted}MiB role=$role ($5)"
        return 1
    fi
    event "[ADMIT] $name request=${wanted}MiB role=$role"
    return 0
}
if admit allocator 1 32 1 ''; then
    /rattle/launcher 32 /rattle/worker &
    allocator_pid=$!
    event "START allocator pid=$allocator_pid limit=32MiB"
fi
admit oversize 2 96 1 'per-job maximum exceeded' || :
admit unauthorized 4 8 0 'role not authorized' || :
if admit quota-probe 8 16 1 ''; then
    /rattle/launcher 16 /rattle/limit-probe &
    probe_pid=$!
    event "START quota-probe pid=$probe_pid limit=16MiB"
fi
admit overcommit 16 24 1 'only 16MiB remains in reservation pool' || :
event 'RESERVE admitted=48MiB remaining=16MiB'
wait "$allocator_pid"
a=$?
wait "$probe_pid"
p=$?
event "EXIT allocator pid=$allocator_pid status=$a (expect 68)"
event "EXIT quota-probe pid=$probe_pid status=$p (expect 0)"
if [ "$a" -ne 68 ] || [ "$p" -ne 0 ]; then
    event '[FAIL] workload execution'
    exit 1
fi
event '[PASS] Supervisor admission and Linux resource enforcement'
exit 0
RATTLE_SOURCE
    cat > "$src/init" <<'RATTLE_SOURCE'
#!/bin/busybox sh
export PATH=/bin
export PS1='rattleos# '
/bin/busybox mount -t proc proc /proc
/bin/busybox mount -t sysfs sysfs /sys
/bin/busybox mount -t devtmpfs devtmpfs /dev 2>/dev/null || :
/bin/busybox hostname rattleos 2>/dev/null || :
printf '\n====================================\n RattleOS 0.0.2 - Supervisor lab\n RAM-only guest | offline\n====================================\n\n'
printf 'Kernel: '
/bin/busybox uname -r
/bin/supervisor start || echo "[FAIL] supervisor boot test"
printf '\nType supervisor status, supervisor start, or poweroff -f.\n'
while :; do
    if /bin/busybox --list | /bin/busybox grep -qx setsid && /bin/busybox --list | /bin/busybox grep -qx cttyhack; then
        /bin/busybox setsid /bin/busybox cttyhack /bin/busybox sh -i
    else
        /bin/busybox sh -i
    fi
    printf '\nShell exited; restarting. Use poweroff -f to shut down.\n'
done
RATTLE_SOURCE
    cat > "$src/upgrade.py" <<'RATTLE_SOURCE'
# Repack the locally generated 0.0.1 archive, keeping its device metadata.
import gzip, sys, stat, hashlib
from pathlib import Path

original, output, policy, worker, launcher, probe, supervisor, init = map(Path,sys.argv[1:])
data=gzip.decompress(original.read_bytes())
pos=0
entries={}
while pos+110<=len(data):
    h=data[pos:pos+110]
    if h[:6]!=b'070701': raise ValueError("Expected newc archive")
    v=[int(h[6+i*8:14+i*8],16) for i in range(13)]
    name=data[pos+110:pos+110+v[11]-1].decode("ascii")
    pos=(pos+110+v[11]+3)&~3
    body=data[pos:pos+v[6]]
    pos=(pos+v[6]+3)&~3
    if name=='TRAILER!!!': break
    if name in entries or name.startswith('/') or '..' in name.split('/'):
        raise ValueError(f"Unexpected archive path: {name}")
    entries[name]=(v[1],body,v[9],v[10])
else:
    raise ValueError("Missing archive trailer")

entries['run']=(stat.S_IFDIR|0o755,b'',0,0)
entries['init']=(stat.S_IFREG|0o755,init.read_bytes(),0,0)
entries['etc/issue']=(stat.S_IFREG|0o644,b'RattleOS 0.0.2 - Supervisor lab\n',0,0)
entries['etc/passwd']=(stat.S_IFREG|0o644,b'root:x:0:0:root:/root:/bin/sh\nnobody:x:65534:65534:workers:/tmp:/bin/sh\n',0,0)
entries['etc/group']=(stat.S_IFREG|0o644,b'root:x:0:\nnogroup:x:65534:\n',0,0)
new={'rattle/policy':policy,'rattle/worker':worker,'rattle/launcher':launcher,
     'rattle/limit-probe':probe,'bin/supervisor':supervisor}
manifest=[]
for name,path in new.items():
    b=path.read_bytes()
    entries[name]=(stat.S_IFREG|0o755,b,0,0)
    manifest.append(f'{hashlib.sha256(b).hexdigest()}  /{name}\n')
entries['etc/rattle-policy.sha256']=(stat.S_IFREG|0o644,''.join(manifest).encode('ascii'),0,0)
# Keep parent dirs before their descendants. All members retain type/mode.
archive=bytearray()
def add(name,mode,body,rmajor,rminor,ino):
    n=name.encode("ascii")+b"\0"
    v=(ino,mode,0,0,2 if stat.S_ISDIR(mode) else 1,0,len(body),0,0,rmajor,rminor,len(n),0)
    archive.extend(b'070701'+b''.join(f'{i:08x}'.encode('ascii') for i in v)+n)
    archive.extend(b'\0'*(-len(archive)%4))
    archive.extend(body)
    archive.extend(b'\0'*(-len(archive)%4))
for i,(name,entry) in enumerate(sorted(entries.items(), key=lambda kv:(kv[0].count('/'),kv[0])),1):
    add(name,*entry,i)
add('TRAILER!!!',0,b'',0,0,len(entries)+1)
temp=output.with_suffix('.tmp')
with temp.open('wb') as f:
    with gzip.GzipFile(filename='',fileobj=f,mode='wb',mtime=0) as z: z.write(archive)
temp.replace(output)
print(f"Created {output} ({output.stat().st_size:,} bytes)")
print("SHA-256:",hashlib.sha256(output.read_bytes()).hexdigest())
RATTLE_SOURCE

    box() {
        nice -n 10 "$bwrap_bin" --unshare-all --die-with-parent --new-session --clearenv --cap-drop ALL \
            --ro-bind "$tools" /tool --ro-bind "$src" /probe --ro-bind "$repo" /src \
            --bind "$out" /out --proc /proc --dev /dev --tmpfs /tmp --setenv HOME /tmp --chdir /tmp -- "$@"
    }
    logic=()
    while IFS= read -r arg; do logic+=(--logic "$arg"); done < "$out/logic.args"
    # Prevent accidental reuse of binaries after a failed build.
    rm -f "$out/policy" "$out/worker" "$out/supervisor.theorem"
    echo "Checking admission-policy theorem (2 threads)..."
    time box /tool/rattle theorem --threads 2 --crate-name supervisor --output /out/supervisor.theorem \
        --logic-hashes /out/logic.hashes "${logic[@]}" --antt Lib.antt=/probe/Lib.antt /probe/main.rt
    echo "Producing verified policy executable..."
    time box /tool/rattle verdict -O3 --threads 2 --crate-name supervisor --output /out/policy \
        --logic-hashes /out/logic.hashes "${logic[@]}" --table-space 1048576 --stack-size 1048576 /out/supervisor.theorem
    mask=0
    box /out/policy || mask=$?
    [[ "$mask" == 9 ]] || fail "Unexpected policy mask: $mask"
    echo "[PASS] Verified policy returned expected admission mask 9."
    echo "Re-linking verified allocator with small runtime reservation..."
    time box /tool/rattle verdict -O3 --threads 2 --crate-name bench --output /out/worker \
        --logic-hashes /out/logic.hashes "${logic[@]}" --table-space 1048576 --stack-size 1048576 /out/bench.theorem
    checksum=0
    box /out/worker || checksum=$?
    [[ "$checksum" == 68 ]] || fail "Unexpected allocator checksum: $checksum"
    echo "[PASS] Allocator checksum 68."
    echo "Building Linux resource-limit adapter and quota test (freestanding C)..."
    for f in launcher limit-probe; do
        gcc -O2 -march=x86-64-v3 -Wall -Wextra -Werror -nostdlib -static -no-pie \
            -ffreestanding -fno-stack-protector "$src/$f.c" "$src/start.S" -o "$out/$f"
    done
    echo "Packing new initramfs; original 0.0.1 archive is unchanged..."
    python3 "$src/upgrade.py" "$lab/rattleos-initramfs.cpio.gz" "$lab/rattleos-supervisor.cpio.gz" \
        "$out/policy" "$out/worker" "$out/launcher" "$out/limit-probe" "$src/supervisor" "$src/init"
fi
[[ "$mode" == "--build-only" ]] && exit 0
[[ -r "$lab/rattleos-supervisor.cpio.gz" ]] || fail "Build the supervisor first."
accel="${RATTLEOS_ACCEL:-auto}"
if [[ "$accel" == auto ]]; then
    if [[ -r /dev/kvm && -w /dev/kvm ]]; then accel=kvm; else accel=tcg; fi
fi
case "$accel" in kvm) cpu=host ;; tcg) cpu=max ;; *) fail "RATTLEOS_ACCEL must be auto, kvm, or tcg" ;; esac
echo "Booting RattleOS 0.0.2 (512 MiB, 1 vCPU, $accel, offline)."
echo "Shutdown: poweroff -f; emergency QEMU exit: Ctrl-a then x."
exec qemu-system-x86_64 -machine q35 -accel "$accel" -cpu "$cpu" -smp 1 -m 512M \
    -kernel "$lab/vmlinuz" -initrd "$lab/rattleos-supervisor.cpio.gz" \
    -append 'console=ttyS0,115200 rdinit=/init quiet loglevel=3' \
    -nic none -no-reboot -nographic
