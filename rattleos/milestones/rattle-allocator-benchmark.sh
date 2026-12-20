#!/usr/bin/env bash
# Reproducible comparison of a bounded logical arena bump allocator.
# Requires the previously prepared Rattle sandbox, verified logic hashes,
# GCC, rustc with x86_64-unknown-linux-musl, Python 3, and bubblewrap.
set -euo pipefail
cd "${RATTLE_SANDBOX:-$HOME/src/rattle-sandbox}"
root="$PWD"
repo="${RATTLE_REPO:-$HOME/src/rattle}"
tools="$root/rattle-x86_64-unknown-linux-musl"
src="$root/experiment/allocator-bench"
out="$root/output/allocator-bench"
bwrap_bin="${BWRAP:-bwrap}"
rustc_bin="${RUSTC:-rustc}"

for command in gcc "$rustc_bin" "$bwrap_bin" python3 timeout; do
    command -v "$command" >/dev/null || { echo "Missing: $command" >&2; exit 1; }
done
test -x "$tools/rattle" || { echo "Missing downloaded Rattle compiler." >&2; exit 1; }
test -d "$repo/rattle/build/call-table/src" || { echo "Missing generated call table from bootstrap." >&2; exit 1; }
test -f "$root/output/verified/logic.hashes" && test -f "$root/output/verified/logic.args" ||
    { echo "Run the earlier verified executable setup first." >&2; exit 1; }
mkdir -p "$src" "$out"
cp "$root/output/verified/logic.hashes" "$root/output/verified/logic.args" "$out/"
echo "Building bounded bump-allocator benchmark (100 million requests)."
cat > "$src/bench.c" <<'BENCH_SOURCE'
#include <stdint.h>
static inline uint16_t bump(uint16_t cursor, uint8_t size) {
    if (cursor > 4096) return 0;
    uint16_t end = cursor + (uint16_t)size;
    return end <= 4096 ? end : (uint16_t)size;
}
int main(void) {
    uint32_t remaining = 100000000u, seed = 0x12345678u;
    uint16_t cursor = 0, checksum = 0;
    while (remaining > 0) {
        seed ^= seed << 13;
        seed ^= seed >> 17;
        seed ^= seed << 5;
        uint8_t size = (uint8_t)(seed % 256);
        cursor = bump(cursor, size);
        checksum ^= cursor;
        remaining -= 1;
    }
    return (uint8_t)(checksum % 251);
}
BENCH_SOURCE
cat > "$src/bench.rs" <<'BENCH_SOURCE'
#[inline]
fn bump(cursor: u16, size: u8) -> u16 {
    if cursor > 4096 { return 0; }
    let end = cursor + size as u16;
    if end <= 4096 { end } else { size as u16 }
}
fn main() {
    let mut remaining = 100000000u32;
    let mut seed = 0x12345678u32;
    let mut cursor = 0u16;
    let mut checksum = 0u16;
    while remaining > 0 {
        seed ^= seed << 13;
        seed ^= seed >> 17;
        seed ^= seed << 5;
        let size = (seed % 256) as u8;
        cursor = bump(cursor, size);
        checksum ^= cursor;
        remaining -= 1;
    }
    std::process::exit((checksum % 251) as i32);
}
BENCH_SOURCE
cat > "$src/main.rt" <<'BENCH_SOURCE'
#[total]
fn bump(cursor: u16, size: u8) -> u16
    ensures { result ≤ 4096 }
{
    if cursor > 4096 { return 0; }
    let end = cursor + size as u16;
    if end <= 4096 { end } else { size as u16 }
}

fn main() -> u8 {
    let mut remaining = 100000000u32;
    let mut seed = 0x12345678u32;
    let mut cursor = 0u16;
    let mut checksum = 0u16;
    while remaining > 0 {
        seed = seed ^ (seed << 13);
        seed = seed ^ (seed >> 17);
        seed = seed ^ (seed << 5);
        let size = (seed % 256) as u8;
        cursor = bump(cursor, size);
        checksum = checksum ^ cursor;
        remaining = remaining - 1;
    }
    (checksum % 251) as u8
}
BENCH_SOURCE
cat > "$src/Lib.antt" <<'BENCH_SOURCE'
from RattleGenerated.Prelude use ThisTarget
mod proofs ⦃this_target : ThisTarget⦄ where
use Rattle.bench.crate.needs as needs
from std.Logic use inl, inr

pub bump {𝓁} : needs.bump-needs {𝓁}
bump = record {
  returns-then-cursor-gt4096 = λ known. grind_qf;
  cast-end = λ known. grind_qf;
  overflow_add-end = λ known. grind_qf;
  cast-result = λ known. grind_qf;
  returns = λ known. elim known.if-end-le4096.branch [ inl way ↦ grind_qf | inr way ↦ grind_qf ];
}

pub main {𝓁} : needs.main-needs {𝓁}
main = record {
  cast-size = λ known. grind_qf;
  overflow_sub-remaining = λ known. grind_qf;
  cast-result = λ known. grind_qf;
}
BENCH_SOURCE
cat > "$src/start.S" <<'BENCH_SOURCE'
.text
.global _start
.type _start, @function
_start:
    xor %ebp, %ebp
    andq $-16, %rsp
    call main
    mov %eax, %edi
    mov $60, %eax
    syscall
    ud2
.section .note.GNU-stack,"",@progbits
BENCH_SOURCE
# Avoid accidentally using stale binaries after a failed build.
rm -f "$out"/bench-{c,rust,rust-checked,unproved,verified} "$out/bench.theorem"
echo "Building C (-O3)..."
if ! time gcc -O3 -march=x86-64-v3 -static "$src/bench.c" -o "$out/bench-c"; then
    echo "Static libc unavailable; using tested freestanding C startup."
    time gcc -O3 -march=x86-64-v3 -nostdlib -static -no-pie -ffreestanding -fno-stack-protector \
        "$src/bench.c" "$src/start.S" -o "$out/bench-c"
fi
echo "Building Rust (-O3, usual release overflow behavior)..."
time "$rustc_bin" --target x86_64-unknown-linux-musl -C opt-level=3 -C target-cpu=x86-64-v3 \
    -C panic=abort -C codegen-units=1 -C overflow-checks=no "$src/bench.rs" -o "$out/bench-rust"
echo "Building Rust (-O3, overflow checks enabled)..."
time "$rustc_bin" --target x86_64-unknown-linux-musl -C opt-level=3 -C target-cpu=x86-64-v3 \
    -C panic=abort -C codegen-units=1 -C overflow-checks=yes "$src/bench.rs" -o "$out/bench-rust-checked"

box() {
    nice -n 10 "$bwrap_bin" --unshare-all --die-with-parent --new-session --clearenv --cap-drop ALL \
        --ro-bind "$tools" /tool --ro-bind "$src" /probe --ro-bind "$repo" /src \
        --bind "$out" /out --proc /proc --dev /dev --tmpfs /tmp --setenv HOME /tmp --chdir /tmp -- "$@"
}
logic=()
while IFS= read -r arg; do logic+=(--logic "$arg"); done < "$out/logic.args"
echo "Building unproved Rattle (-O3)..."
time box /tool/rattle build --unproved -O3 --threads 2 --crate-name bench --output /out/bench-unproved bench=/probe/main.rt
echo "Checking allocator theorem (2 threads)..."
time box /tool/rattle theorem --threads 2 --crate-name bench --output /out/bench.theorem \
    --logic-hashes /out/logic.hashes "${logic[@]}" --antt Lib.antt=/probe/Lib.antt /probe/main.rt
echo "Compiling verified Rattle (-O3)..."
time box /tool/rattle verdict -O3 --threads 2 --crate-name bench --output /out/bench-verified \
    --logic-hashes /out/logic.hashes "${logic[@]}" /out/bench.theorem

# Time all programs in the same minimal read-only sandbox, on the same CPU.
# Timeout is external to Python to avoid polling quantization in timings.
python3 - "$out" "$bwrap_bin" <<'PYBENCH'
import os, sys, subprocess, statistics, time, json
from pathlib import Path

out, bwrap = sys.argv[1:]
available = os.sched_getaffinity(0)
cpu = int(os.environ.get("BENCH_CPU", max(available)))
if cpu not in available:
    raise SystemExit(f"BENCH_CPU={cpu} is unavailable; available CPUs: {sorted(available)}")
os.sched_setaffinity(0, {cpu})
names = {
    "C -O3": "bench-c",
    "Rust -O3": "bench-rust",
    "Rust -O3 (overflow checks)": "bench-rust-checked",
    "Rattle -O3 (unproved)": "bench-unproved",
    "Rattle -O3 (verified)": "bench-verified",
}
base = ["timeout", "30s", bwrap, "--unshare-all", "--die-with-parent", "--new-session",
        "--clearenv", "--cap-drop", "ALL", "--ro-bind", out, "/out",
        "--proc", "/proc", "--dev", "/dev", "--tmpfs", "/tmp", "--setenv", "HOME", "/tmp",
        "--chdir", "/tmp", "--"]
def run(name):
    start = time.perf_counter()
    result = subprocess.run(base + ["/out/" + names[name]])
    elapsed = time.perf_counter() - start
    if result.returncode != 68:
        raise SystemExit(f"{name}: expected checksum exit status 68, got {result.returncode}")
    return elapsed

print(f"CPU {cpu}: 100,000,000 requests, one warmup and seven timed runs per executable.")
print("Each program returns checksum 68 (not a crash).")
labels = list(names)
for name in labels:
    run(name)
results = {name: [] for name in labels}
for i in range(7):
    for name in labels[i % len(labels):] + labels[:i % len(labels)]:
        results[name].append(run(name))
    print(f"Round {i + 1}/7", flush=True)
print(f'{"Variant":30} {"Median ms":>11} {"Min ms":>11} {"Max ms":>11} {"M req/s":>11}')
for name, values in results.items():
    median = statistics.median(values)
    print(f"{name:30} {1000*median:11.2f} {1000*min(values):11.2f} {1000*max(values):11.2f} {100/median:11.1f}")
path = Path(out) / "results.json"
path.write_text(json.dumps({"CPU": cpu, "requests": 100_000_000, "checksum": 68,
                           "seconds": results}, indent=2) + "\n")
print(f"Raw results: {path}")
PYBENCH
