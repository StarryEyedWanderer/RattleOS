#!/usr/bin/env bash
# RattleOS 0.0.8: mandatory ring-3 admission gate (development lab).
# Offline QEMU, no physical disk, network, root, passthrough, or host installs.
set -euo pipefail
mode="${1:-}"
case "$mode" in ""|--build-only|--boot-only) ;; *) echo "Usage: bash $0 [--build-only|--boot-only]" >&2; exit 2 ;; esac
sandbox="${RATTLE_SANDBOX:-$HOME/src/rattle-sandbox}"
repo="${RATTLE_REPO:-$HOME/src/rattle}"
lab="${RATTLEOS_DIR:-$HOME/src/rattleos-lab}"
oldsrc="$sandbox/experiment/kernel10-fix"
oldout="$sandbox/output/kernel10"
src="$sandbox/experiment/gate12"
out="$sandbox/output/gate12"
tools="$sandbox/rattle-x86_64-unknown-linux-musl"
bwrap_bin="${BWRAP:-bwrap}"
image="$lab/rattleos-admission.elf"
pkg="$lab/packages/resource-reference.rpk"
verifier="$sandbox/experiment/package11/rpk.py"
fail() { echo "ERROR: $*" >&2; exit 1; }
if [[ "$mode" != --build-only ]]; then
    command -v qemu-system-x86_64 >/dev/null || fail "Missing QEMU."
fi
if [[ "$mode" != --boot-only ]]; then
    for cmd in gcc as ld objcopy python3 sha256sum "$bwrap_bin" nice; do
        command -v "$cmd" >/dev/null || fail "Missing $cmd."
    done
    [[ -d "$oldsrc" && -d "$oldout" ]] || fail "Run the milestone 10A fixed ABI build first."
    [[ -r "$pkg" && -r "$verifier" ]] || fail "Run milestone 11 (rattleos-packages.sh) first."
    [[ -x "$tools/rattle" && -x "$tools/antt" ]] || fail "Missing Rattle toolchain."
    printf '%s  %s\n' f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0 "$tools/rattle" | sha256sum -c - || fail "Unapproved Rattle compiler."
    printf '%s  %s\n' d0c5009a2caf3a12c0257a93821281ee17e197efe77560d6b2658cbfbcccb6fe "$tools/antt" | sha256sum -c - || fail "Unapproved AnTT checker."
    printf '%s  %s\n' eeb38646b902c37d5da238f926688c351de8458dd4c402935eb4798e45948cd6 "$verifier" | sha256sum -c - || fail "Milestone 11 verifier differs from audited implementation."
    mkdir -p "$src" "$out" "$lab"
    (
        cd "$oldsrc"
        sha256sum -c - <<'BASE_HASHES'
36e46f32434f901c6bbe8417bee55a118507fa96eeed415788077d0f35730392  allocator.h
8e0e1d53aa4b0a43d6883e153d597200b197e584ed50648b72b3fcf52c5468eb  scheduler.h
c64748f04000838c8bfbed5d395ff4cce1fdf6781f3c0ce84c6c09212c4d2200  serial_ring.h
29d65725740a655158972c3bd0ea708c5b15bafeebcc221d36a4f23260a54c75  boot.ld
0e52044b03df8ffb22d7188e6d10a8cb13617d464e4c100c725fbd3612665dfa  restore.inc
dbac5411365833ab1b2b5710a0ae636857c92850c0e86375508a3d91eb7a9bcb  export_allocator.py
a659bb1e6e10830c0e174837e0cc8aa419211f8f64916e9e61da2b2ee5c05981  export_scheduler.py
42ecc52f5b0b543cb8c9cfcd4efb402dfba29c152927cfd2008926854fb04cb7  verify_load.py
BASE_HASHES
    ) || fail "Earlier kernel base differs from audited sources."
    for name in allocator.h scheduler.h serial_ring.h boot.ld restore.inc export_allocator.py export_scheduler.py verify_load.py; do
        cp "$oldsrc/$name" "$src/$name"
    done
    cp "$oldout/logic.args" "$oldout/logic.hashes" "$out/"
    (
        cd "$out"
        sha256sum -c - <<'LOGIC_HASHES'
491338c86cd94e6d0281df77dcde5a178142684b1954b6b163bc8a1470a5023c  logic.args
7687711a4d6877d1e9086934145c6e92cda9b10fcd5c7fcdbdb13c5b9ca1f985  logic.hashes
LOGIC_HASHES
    ) || fail "Logic identity mismatch."
    cp "$pkg" "$out/reference.rpk"
    printf '%s  %s\n' c75c191ed4f72429ad49e3bb9c39d5c4b81ea92db7c28b6cf0bd667661dae046 "$out/reference.rpk" | sha256sum -c - || fail "Reference package differs; cannot admit."
    echo "Independently checking packaged proof and executable (milestone 11 replay)..."
    python3 -u "$verifier" verify "$out/reference.rpk" --sandbox "$sandbox" --repo "$repo" --bwrap "$bwrap_bin" 2>&1 | tee "$out/package-replay.log"
    printf '%s  %s\n' c75c191ed4f72429ad49e3bb9c39d5c4b81ea92db7c28b6cf0bd667661dae046 "$out/reference.rpk" | sha256sum -c - || fail "Reference snapshot changed."
    echo "Building RattleOS 0.0.8 admission lab."
    cat > "$src/main.rt" <<'GATE_SOURCE'
// Return 1 only for the authorized development profile with a two-frame grant.
// Mode 0 is strict trusted mode, forbidden until the full OS is proved.
#[inline(never)]
#[total]
pub fn admit(mode: u32, identity: u32, grant: u32) -> u32
    ensures codes { (result ≡ 0) ⊎ (result ≡ 1) }
    ensures strict { (mode ≡ 0) → result ≡ 0 }
    ensures allow { ((mode ≡ 1) × (identity ≡ 1) × (2 ≤ grant)) → result ≡ 1 }
    ensures sound { (result ≡ 1) → (mode ≡ 1) × (identity ≡ 1) × (2 ≤ grant) }
{
    if mode != 1 { return 0; }
    if identity != 1 { return 0; }
    if grant < 2 { return 0; }
    1
}
fn main() -> u8 {
    if admit(1,1,2)!=1 {return 1;}
    if admit(0,1,2)!=0 {return 2;}
    if admit(1,0,2)!=0 {return 3;}
    if admit(1,1,1)!=0 {return 4;}
    0
}
GATE_SOURCE
    cat > "$src/Lib.antt" <<'GATE_SOURCE'
from RattleGenerated.Prelude use ThisTarget
mod proofs ⦃this_target : ThisTarget⦄ where
use Rattle.gatecore.crate.needs as needs

pub admit {𝓁} : needs.admit-needs {𝓁}
admit = record {
  returns-then-mode-ne1-clause-codes = λ known. grind_qf;
  returns-then-mode-ne1-clause-strict = λ known. λ allowed. grind_qf;
  returns-then-mode-ne1-clause-allow = λ known. λ allowed. grind_qf;
  returns-then-mode-ne1-clause-sound = λ known. λ allowed. grind_qf;
  returns-then-identity-ne1-clause-codes = λ known. grind_qf;
  returns-then-identity-ne1-clause-strict = λ known. λ allowed. grind_qf;
  returns-then-identity-ne1-clause-allow = λ known. λ allowed. grind_qf;
  returns-then-identity-ne1-clause-sound = λ known. λ allowed. grind_qf;
  returns-then-grant-lt2-clause-codes = λ known. grind_qf;
  returns-then-grant-lt2-clause-strict = λ known. λ allowed. grind_qf;
  returns-then-grant-lt2-clause-allow = λ known. λ allowed. grind_qf;
  returns-then-grant-lt2-clause-sound = λ known. λ allowed. grind_qf;
  returns-clause-codes = λ known. grind_qf;
  returns-clause-strict = λ known. λ allowed. grind_qf;
  returns-clause-allow = λ known. λ allowed. grind_qf;
  returns-clause-sound = λ known. λ allowed. grind_qf;
}
GATE_SOURCE
    cat > "$src/sha256.h" <<'GATE_SOURCE'
#ifndef GATE_SHA256_H
#define GATE_SHA256_H
#include <stdint.h>
#include <stddef.h>
static const uint32_t sha_k[64]={
0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2};
static inline uint32_t rr(uint32_t x,unsigned r) {return (x>>r)|(x<<(32-r));}
static void sha_block(uint32_t h[8],const uint8_t *p) {
    uint32_t w[64];
    for(unsigned i=0;i<16;i++) {
        const uint8_t *b=p+4*i;
        w[i]=((uint32_t)b[0]<<24)|((uint32_t)b[1]<<16)|((uint32_t)b[2]<<8)|b[3];
    }
    for(unsigned i=16;i<64;i++) {
        uint32_t u=w[i-15],v=w[i-2];
        w[i]=w[i-16]+(rr(u,7)^rr(u,18)^(u>>3))+w[i-7]+(rr(v,17)^rr(v,19)^(v>>10));
    }
    uint32_t a=h[0],b=h[1],c=h[2],d=h[3],e=h[4],f=h[5],g=h[6],z=h[7];
    for(unsigned i=0;i<64;i++) {
        uint32_t t1=z+(rr(e,6)^rr(e,11)^rr(e,25))+((e&f)^((~e)&g))+sha_k[i]+w[i];
        uint32_t t2=(rr(a,2)^rr(a,13)^rr(a,22))+((a&b)^(a&c)^(b&c));
        z=g;g=f;f=e;e=d+t1;d=c;c=b;b=a;a=t1+t2;
    }
    h[0]+=a;h[1]+=b;h[2]+=c;h[3]+=d;h[4]+=e;h[5]+=f;h[6]+=g;h[7]+=z;
}
// Only invoked with bounded local buffers; bit-length arithmetic uses uint64_t.
static void sha256(const uint8_t *p,size_t n,uint8_t out[32]) {
    uint32_t h[8]={0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19};
    uint64_t bits=(uint64_t)n*8;
    while(n>=64) {sha_block(h,p);p+=64;n-=64;}
    uint8_t tail[128];
    for(unsigned i=0;i<128;i++)tail[i]=0;
    for(size_t i=0;i<n;i++)tail[i]=p[i];
    tail[n]=0x80;
    unsigned len=n<56?64:128;
    for(unsigned i=0;i<8;i++)tail[len-1-i]=(uint8_t)(bits>>(8*i));
    sha_block(h,tail);
    if(len==128)sha_block(h,tail+64);
    for(unsigned i=0;i<8;i++)for(unsigned j=0;j<4;j++)out[i*4+j]=(uint8_t)(h[i]>>(24-8*j));
}
static int bytes_equal(const uint8_t *a,const uint8_t *b,size_t n) {
    unsigned v=0;for(size_t i=0;i<n;i++)v|=a[i]^b[i];return v==0;
}
#endif
GATE_SOURCE
    cat > "$src/prepare_package.py" <<'GATE_SOURCE'
"""Bind the exact independently replayed RPK, and create a rehashed negative fixture.
No runtime offsets are accepted from a guest package: the allowlist fixes them.
"""
import hashlib,struct,json,sys
from pathlib import Path
P="c75c191ed4f72429ad49e3bb9c39d5c4b81ea92db7c28b6cf0bd667661dae046"
ELF="d2a6ae2a88bcf02997b0fb9a6918b0d1a6454a13e03c3d869becec046f653909"
def sha(b):return hashlib.sha256(b).hexdigest()
def check(ok,msg):
    if not ok:raise SystemExit(msg)
raw=Path(sys.argv[1]).read_bytes()
check(sha(raw)==P and len(raw)==344925,"Refusing an unknown package identity")
magic,m=struct.unpack_from("<8sI",raw)
check(magic==b"RATTLEP1","incorrect magic")
man=json.loads(raw[12:12+m])
base=12+m
off=base
for r in man["sections"]:
    if r["name"]=="executable":break
    off+=r["size"]
e=raw[off:]
check(sha(e)==ELF and len(e)==r["size"],"incorrect payload")
status=bytes.fromhex("483bf77606b807000000c34885d27506b801000000c3482bfe483bd77606b803000000c333c0c3")
after=bytes.fromhex("483bf77604488bc6c34885d27504488bc6c3482bfe483bd77604488bc6c34803f2488bc6c3")
check(e[0x3000:0x3000+len(status)]==status and e[0x3030:0x3030+len(after)]==after,"unknown leaf")
# Mutate an instruction in status, recompute executable digest in package manifest.
bad=bytearray(raw)
bad[off+0x3000]^=1
new=sha(bad[off:]).encode()
needle=ELF.encode()
pos=raw.index(needle,12,base)
check(raw[12:base].count(needle)==1,"unexpected duplicate digest")
bad[pos:pos+64]=new
check(sha(bad[off:])==new.decode(),"bad test fixture")
def cbytes(b):return "{"+",".join("0x%02x"%v for v in b)+"}"
Path(sys.argv[2]).write_text(f"""#ifndef PACKAGE_ID_H
#define PACKAGE_ID_H
#define RPK_SIZE {len(raw)}u
#define RPK_ID "{P}"
#define LEAF_STATUS_OFF {off+0x3000}u
#define LEAF_STATUS_LEN {len(status)}u
#define LEAF_AFTER_OFF {off+0x3030}u
#define LEAF_AFTER_LEN {len(after)}u
#define FORGE_DIGEST_OFF {pos}u
#define FORGE_BYTE_OFF {off+0x3000}u
static const uint8_t package_id[32]={cbytes(bytes.fromhex(P))};
static const uint8_t forged_digest[64]={cbytes(new)};
#endif
""")
print("[PASS] Exact RPK identity and both executable leaf slices bound.")
GATE_SOURCE
    cat > "$src/gate_identity.h" <<'GATE_SOURCE'
#ifndef GATE_IDENTITY_H
#define GATE_IDENTITY_H
#include "sha256.h"
#include "package_id.h"
extern uint32_t rattle_admit(uint32_t mode,uint32_t identity,uint32_t grant);
static uint32_t exact_package(const uint8_t *p,size_t n) {
    if(n!=RPK_SIZE || !p) return 0;
    uint8_t h[32]; sha256(p,n,h);
    return (uint32_t)bytes_equal(h,package_id,32);
}
static int gate_decision(const uint8_t *p,size_t n,uint32_t mode,uint32_t grant) {
    return rattle_admit(mode,exact_package(p,n),grant)==1;
}
#endif
GATE_SOURCE
    cat > "$src/user_runtime.h" <<'GATE_SOURCE'
#ifndef USER_RUNTIME_H
#define USER_RUNTIME_H
#include "gate_identity.h"
#define USER_BASE 0x40000000ull
#define USER_TOP 0x40200000ull
#define USER_STACK_LO (USER_TOP-4096ull)
#define USER_PAGES 512u
#define RETURN_SENTINEL (USER_BASE+4096ull)
#define EXITED 1u
#define FAULTED 2u
#define TIMEOUT 3u
#define LOAD_FAILED 4u
#define USER_BUDGET 100u
#define PTE_P 1ull
#define PTE_W 2ull
#define PTE_U 4ull
#define PTE_NX (1ull<<63)
extern uint64_t gdt[],pd[];
extern uint8_t user_kernel_stack[],user_kernel_stack_top[];
extern void enter_user(uint64_t entry,uint64_t sp,uint64_t cr3,uint64_t a,uint64_t b,uint64_t c);
extern void syscall_entry(void);
extern const uint8_t rpk_start[],rpk_end[],raw_elf_start[],raw_elf_end[];
static uint8_t forged_package[RPK_SIZE];
struct __attribute__((packed)) tss64 {
    uint32_t reserved0;
    uint64_t rsp[3],reserved1,ist[7],reserved2;
    uint16_t reserved3,iomap;
};
_Static_assert(sizeof(struct tss64)==104,"TSS layout");
_Static_assert(offsetof(struct tss64,rsp)==4,"RSP0 offset");
static struct tss64 tss;
static uint64_t user_pml4[512] __attribute__((aligned(4096)));
static uint64_t user_pdpt[512] __attribute__((aligned(4096)));
static uint64_t user_pd[512] __attribute__((aligned(4096)));
static uint64_t user_pt[512] __attribute__((aligned(4096)));
static uint32_t user_phys[USER_PAGES]; // verified allocator page IDs, 0 = unmapped
static uint64_t kernel_cr3,user_started;
static volatile uint32_t user_active;
static uint32_t user_kind;
static uint64_t user_result,user_runs,user_faults,user_timeouts,user_denied,exec_maps;
static uint32_t active_mode=1; // development-only; strict is a one-way lock

/* Assembly records the selector seen on the user-exit path. */
volatile uint16_t user_exit_ss;
static uint64_t rdmsr64(uint32_t msr) {
    uint32_t lo,hi; __asm__ volatile("rdmsr":"=a"(lo),"=d"(hi):"c"(msr));
    return ((uint64_t)hi<<32)|lo;
}
static void wrmsr64(uint32_t msr,uint64_t v) {
    __asm__ volatile("wrmsr"::"c"(msr),"a"((uint32_t)v),"d"((uint32_t)(v>>32)):"memory");
}
static void cpuid(uint32_t leaf,uint32_t *a,uint32_t *d) {
    uint32_t b,c; __asm__ volatile("cpuid":"=a"(*a),"=b"(b),"=c"(c),"=d"(*d):"a"(leaf),"c"(0));
    (void)b;(void)c;
}
static int user_arch_init(void) {
    uint32_t a,d;
    cpuid(0x80000000,&a,&d); if(a<0x80000001) return 0;
    cpuid(0x80000001,&a,&d); if((d&((1u<<20)|(1u<<11)))!=((1u<<20)|(1u<<11))) return 0;
    __asm__ volatile("mov %%cr3,%0":"=r"(kernel_cr3));
    tss.rsp[0]=(uintptr_t)user_kernel_stack_top;
    tss.iomap=sizeof(tss); // beyond descriptor limit: deny all ring-3 I/O
    uint64_t base=(uintptr_t)&tss,lim=sizeof(tss)-1;
    gdt[5]=(lim&0xffff)|((base&0xffffff)<<16)|(0x89ull<<40)|((lim&0xf0000)<<32)|((base&0xff000000)<<32);
    gdt[6]=base>>32;
    __asm__ volatile("ltr %0"::"r"((uint16_t)0x28):"memory");
    wrmsr64(0xc0000080,rdmsr64(0xc0000080)|1ull|(1ull<<11)); // SCE, NXE
    wrmsr64(0xc0000081,(0x10ull<<48)|(0x08ull<<32)); // STAR
    wrmsr64(0xc0000082,(uintptr_t)syscall_entry); // LSTAR
    wrmsr64(0xc0000084,(1ull<<8)|(1ull<<9)|(1ull<<10)|(3ull<<12)|(1ull<<14)|(1ull<<18)); // SFMASK
    uint64_t cr0; __asm__ volatile("mov %%cr0,%0":"=r"(cr0));
    cr0|=(1ull<<16)|(1ull<<3); // WP, TS (no FP/SIMD state support yet)
    __asm__ volatile("mov %0,%%cr0"::"r"(cr0):"memory");
    return 1;
}
static void user_tables_init(void) {
    for(unsigned i=0;i<512;i++) {
        user_pml4[i]=user_pdpt[i]=user_pd[i]=user_pt[i]=0;
        user_phys[i]=0;
    }
    user_pml4[0]=(uintptr_t)user_pdpt|PTE_P|PTE_W|PTE_U;
    user_pdpt[0]=(uintptr_t)pd|PTE_P|PTE_W; // original identity-map, SUPERVISOR only
    user_pdpt[1]=(uintptr_t)user_pd|PTE_P|PTE_W|PTE_U;
    user_pd[0]=(uintptr_t)user_pt|PTE_P|PTE_W|PTE_U;
}
// No generic ELF loader. Only a single selected fixed leaf is loaded from the
// exact admitted package, on a fresh two-frame address space.
static int user_map_nx(uint32_t p) {
    if(p>=USER_PAGES || user_phys[p]) return 0;
    uint32_t phys=alloc_page();
    if(!phys) return 0;
    user_phys[p]=phys;
    user_pt[p]=(uint64_t)phys*4096|PTE_P|PTE_U|PTE_W|PTE_NX;
    return 1;
}
static void user_release(void) {
    for(unsigned i=0;i<USER_PAGES;i++) if(user_phys[i]) {
        user_pt[i]=0;
        if(!free_page(user_phys[i])) fail("User frame release");
        user_phys[i]=0;
    }
}
static struct irq_frame *finish_user(uint32_t kind,uint64_t result) {
    user_kind=kind;user_result=result;
    if(kind==FAULTED) user_faults++;
    if(kind==TIMEOUT) user_timeouts++;
    user_active=0;
    __asm__ volatile("mov %0,%%cr3"::"r"(kernel_cr3):"memory");
    return 0;
}
static struct irq_frame *user_interrupt(struct irq_frame *f) {
    uintptr_t frame=(uintptr_t)f,lo=(uintptr_t)user_kernel_stack,hi=(uintptr_t)user_kernel_stack_top;
    if(!user_active || frame<lo || frame>hi-sizeof *f || (uint16_t)f->cs!=0x23 || (uint16_t)f->ss!=0x1b)
        fail("Malformed ring-3 interrupt frame");
    switch(f->vector) {
    case 32:
        ticks++;task_ticks[0]++;
        if(in8(0x3fd)&1) {uart_fallback++;receive_uart();}
        eoi();
        if(ticks-user_started>=USER_BUDGET) return finish_user(TIMEOUT,0);
        break;
    case 36: uart_irqs++;receive_uart();eoi();break;
    case 39: out8(0x20,0x0b);if(in8(0x20)&0x80)eoi();break;
    case 47: out8(0xa0,0x0b);if(in8(0xa0)&0x80)out8(0xa0,0x20);eoi();break;
    case 256: // leaf has zero syscall/effect authority: fail closed.
        return finish_user(FAULTED,256);
    case 14: {
        uint64_t cr2;
        __asm__ volatile("mov %%cr2,%0":"=r"(cr2));
        // RET has consumed the sole stack word and attempted to fetch from an
        // unmapped sentinel. No executable return trampoline is injected.
        if(cr2==RETURN_SENTINEL && f->rip==RETURN_SENTINEL &&
           f->rsp==USER_TOP && f->error==0x14 && !user_pt[1])
            return finish_user(EXITED,f->rax);
        return finish_user(FAULTED,14);
    }
    default:
        return finish_user(FAULTED,f->vector);
    }
    if((f->rip<USER_BASE || f->rip>=USER_BASE+4096) && f->rip!=RETURN_SENTINEL)
        return finish_user(FAULTED,13);
    if(f->rsp<USER_STACK_LO || f->rsp>USER_TOP) return finish_user(FAULTED,13);
    f->rflags=(f->rflags&0xcd5ull)|0x202ull;
    return f;
}
static void wait_ticks(uint64_t n);
static int run_candidate(const uint8_t *pkg,size_t len,uint32_t requested_mode,uint32_t quota,
                         unsigned which,uint64_t a,uint64_t b,uint64_t c,uint64_t *result) {
    // Single CPU; interrupts disabled during hash, frame allocation, copy and
    // sealing. The candidate is either static kernel rodata or private fixture.
    irq_off();
    uint32_t before=count_state(USED),free_frames=count_state(FREE);
    uint32_t grant=quota<free_frames?quota:free_frames;
    uint32_t mode=active_mode==1?requested_mode:0;
    uint64_t runs_before=user_runs,maps_before=exec_maps;
    if(which>1 || !gate_decision(pkg,len,mode,grant)) {
        user_denied++;
        if(count_state(USED)!=before || user_runs!=runs_before || exec_maps!=maps_before)
            fail("Denied execution changed frame or entry state");
        irq_on();
        print("[DENY] No executable mapping: ");
        if(mode!=1)print("strict mode locked");
        else if(grant<2)print("two-frame grant required");
        else print("unrecognized package identity or leaf");
        put('\n');
        return 0;
    }
    // Gate has approved this exact immutable candidate under development policy.
    uint32_t old1=ready[1],old2=ready[2];ready[1]=ready[2]=0;
    user_tables_init();
    user_kind=LOAD_FAILED;user_result=0;
    if(user_map_nx(0) && user_map_nx(USER_PAGES-1)) {
        size_t off=which?LEAF_AFTER_OFF:LEAF_STATUS_OFF;
        size_t n=which?LEAF_AFTER_LEN:LEAF_STATUS_LEN;
        if(off>len || n>len-off || n>4096)fail("Approved leaf outside package");
        volatile uint8_t *dst=(volatile uint8_t *)page_words(user_phys[0]);
        for(size_t i=0;i<n;i++)dst[i]=pkg[off+i];
        for(size_t i=0;i<n;i++)if(dst[i]!=pkg[off+i])fail("Copied instruction mismatch");
        volatile uint64_t *stack=(volatile uint64_t *)page_words(user_phys[USER_PAGES-1]);
        stack[511]=RETURN_SENTINEL;
        if((user_pt[0]&(PTE_NX|PTE_W))!=(PTE_NX|PTE_W) ||
           (user_pt[USER_PAGES-1]&(PTE_NX|PTE_W))!=(PTE_NX|PTE_W) ||
           user_pt[1] || count_state(USED)!=before+2)fail("Invalid staging mappings");
        // W^X: drop W and NX in a single PTE write before loading this CR3.
        user_pt[0]=(uint64_t)user_phys[0]*4096|PTE_P|PTE_U;
        exec_maps++;
        if((user_pt[0]&(PTE_W|PTE_NX))!=0)fail("Executable page permission");
        user_runs++;user_active=1;user_started=ticks;
        enter_user(USER_BASE,USER_TOP-8,(uintptr_t)user_pml4,a,b,c);
        if(user_active)fail("Unexpected user return");
        uint16_t ss,cs;uint64_t flags,cr3;
        __asm__ volatile("mov %%ss,%0; mov %%cs,%1; pushfq; popq %2; mov %%cr3,%3"
            :"=r"(ss),"=r"(cs),"=r"(flags),"=r"(cr3)::"memory");
        if(ss!=0x10||cs!=8||(flags&0x200)||cr3!=kernel_cr3)fail("Incorrect kernel return state");
    }
    user_release();
    for(unsigned i=0;i<USER_PAGES;i++)if(user_pt[i]||user_phys[i])fail("Mapping not reclaimed");
    if(count_state(USED)!=before)fail("User frame accounting");
    ready[1]=old1;ready[2]=old2;
    irq_on();
    wait_ticks(2);
    if(user_kind!=EXITED) {
        print("[FAIL] Leaf did not complete: kind=");dec(user_kind);print(" detail=");dec(user_result);put('\n');
        return 0;
    }
    *result=user_result;
    return 1;
}
static size_t package_size(void) {return ((size_t)((uintptr_t)rpk_end-(uintptr_t)rpk_start));}
static void prepare_forgery(void) {
    if(package_size()!=RPK_SIZE)fail("Embedded package size");
    for(size_t i=0;i<RPK_SIZE;i++)forged_package[i]=rpk_start[i];
    forged_package[FORGE_BYTE_OFF]^=1;
    for(unsigned i=0;i<64;i++)forged_package[FORGE_DIGEST_OFF+i]=forged_digest[i];
}
static int deny_tests(void) {
    uint64_t v=0x4321,runs=user_runs,maps=exec_maps;
    uint32_t used=count_state(USED);
    if(run_candidate(rpk_start,package_size(),0,2,0,0,0,0,&v))return 0;
    if(run_candidate(raw_elf_start,((size_t)((uintptr_t)raw_elf_end-(uintptr_t)raw_elf_start)),1,2,0,0,0,0,&v))return 0;
    if(run_candidate(rpk_start,package_size()-1,1,2,0,0,0,0,&v))return 0;
    if(run_candidate(forged_package,RPK_SIZE,1,2,0,0,0,0,&v))return 0;
    if(run_candidate(rpk_start,package_size(),1,1,0,0,0,0,&v))return 0;
    if(v!=0x4321||runs!=user_runs||maps!=exec_maps||used!=count_state(USED))return 0;
    print("[PASS] Strict, raw ELF, truncated, rehashed forgery, and inadequate grant denied before executable mapping\n");
    return 1;
}
static int charge(uint64_t limit,uint64_t used,uint64_t units,uint64_t *status,uint64_t *after) {
    if(!run_candidate(rpk_start,package_size(),1,2,0,limit,used,units,status))return 0;
    return run_candidate(rpk_start,package_size(),1,2,1,limit,used,units,after);
}
static int gate_test(void) {
    if(!deny_tests())return 0;
    if(active_mode!=1) {print("[PASS] Strict locked: no execution permitted\n");return 1;}
    static const uint64_t cases[][5]={
        {100,20,30,0,50},{100,20,80,0,100},{100,20,81,3,20},
        {100,20,0,1,20},{100,101,0,7,101},
        {UINT64_MAX,UINT64_MAX-1,2,3,UINT64_MAX-1},
        {UINT64_MAX,UINT64_MAX-1,1,0,UINT64_MAX}
    };
    for(unsigned i=0;i<sizeof cases/sizeof cases[0];i++) {
        uint64_t s,v;
        if(!charge(cases[i][0],cases[i][1],cases[i][2],&s,&v)||
           s!=cases[i][3]||v!=cases[i][4])return 0;
    }
    print("[PASS] 14 gated ring-3 leaf calls; successful returns, bounds, overflow, W^X, and frame reclamation\n");
    return 1;
}
static void user_stats(void) {
    print("Gate mode: ");print(active_mode==1?"development reference only":"STRICT LOCKED");
    print(" | denied: ");dec(user_denied);print(" | executable mappings: ");dec(exec_maps);
    print(" | ring-3 entries: ");dec(user_runs);print(" | faults: ");dec(user_faults);
    print(" | timeouts: ");dec(user_timeouts);put('\n');
}
#endif
GATE_SOURCE
    cat > "$src/boot.S" <<'GATE_SOURCE'
/* Trusted Multiboot 1 entry and x86-64 exception bridge. */
.set MB_MAGIC, 0x1badb002
.set MB_FLAGS, 3
.section .multiboot,"a",@progbits
.balign 4
.long MB_MAGIC,MB_FLAGS,-(MB_MAGIC+MB_FLAGS)
.section .text.boot,"ax",@progbits
.code32
.global _start
_start:
    cli
    cld
    cmpl $0x2badb002,%eax
    jne boot_fail
    movl %ebx,mb_info
    movl $stack_top,%esp
    movl $page_tables,%edi
    xorl %eax,%eax
    movl $(3*4096/4),%ecx
    rep stosl
    movl $pdpt,%eax
    orl $3,%eax
    movl %eax,pml4
    movl $pd,%eax
    orl $3,%eax
    movl %eax,pdpt
    /* Identity-map the first 64 MiB; allocator uses only 2-16 MiB. */
    movl $pd,%edi
    movl $0x83,%eax
    movl $32,%ecx
1:  movl %eax,0(%edi)
    movl $0,4(%edi)
    addl $0x200000,%eax
    addl $8,%edi
    loop 1b
    lgdt gdt_ptr
    movl %cr4,%eax
    orl $0x20,%eax
    movl %eax,%cr4
    movl $pml4,%eax
    movl %eax,%cr3
    movl $0xc0000080,%ecx
    rdmsr
    orl $0x100,%eax
    wrmsr
    movl %cr0,%eax
    orl $0x80000001,%eax
    movl %eax,%cr0
    ljmp $0x08,$long_mode
boot_fail:
    movw $0xf4,%dx
    movl $0x11,%eax
    outl %eax,%dx
    cli
2:  hlt
    jmp 2b
.code64
long_mode:
    movw $0x10,%ax
    movw %ax,%ds
    movw %ax,%es
    movw %ax,%ss
    movw %ax,%fs
    movw %ax,%gs
    movl $stack_top,%esp
    andq $-16,%rsp
    cld
    /* BSS memory is zeroed by the ELF loader; tables explicitly initialized. */
    movl mb_info(%rip),%edi
    call kernel_main
    jmp boot_fail64
boot_fail64:
    movw $0xf4,%dx
    movl $0x11,%eax
    outl %eax,%dx
    cli
3:  hlt
    jmp 3b
/* Normalize the vector/error-code pair for exceptions. */
.macro ISR vec err=0
isr\vec:
    .if \err == 0
    pushq $0
    .endif
    pushq $\vec
    jmp exception_common
.endm
ISR 0, 0
ISR 1, 0
ISR 2, 0
ISR 3, 0
ISR 4, 0
ISR 5, 0
ISR 6, 0
ISR 7, 0
ISR 8, 1
ISR 9, 0
ISR 10, 1
ISR 11, 1
ISR 12, 1
ISR 13, 1
ISR 14, 1
ISR 15, 0
ISR 16, 0
ISR 17, 1
ISR 18, 0
ISR 19, 0
ISR 20, 0
ISR 21, 1
ISR 22, 0
ISR 23, 0
ISR 24, 0
ISR 25, 0
ISR 26, 0
ISR 27, 0
ISR 28, 0
ISR 29, 1
ISR 30, 1
ISR 31, 0
ISR 32, 0
ISR 36, 0
ISR 39, 0
ISR 47, 0
ISR 255, 0
exception_common:
    cld
    pushq %rax
    pushq %rbx
    pushq %rcx
    pushq %rdx
    pushq %rsi
    pushq %rdi
    pushq %rbp
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rsp,%rdi
    andq $-16,%rsp
    call interrupt_dispatch
    /* C selects a saved task frame. Resume it with the complete register set. */
    testq %rax,%rax
    jz user_leave
    .include "restore.inc"

/* CPU-bound workers: no calls, CLI, HLT, or voluntary yield.
   Register and stack sentinels catch corruption across timer context switches.
   RDI is the task slot (1 or 2). */
.global worker_entry
.type worker_entry,@function
worker_entry:
    movq %rdi,%rbx
    movabsq $0x5241545400000000,%r12
    orq %rbx,%r12
    movq %r12,%r13
    notq %r13
    movq %r12,(%rsp)
worker_loop:
    cmpq $1,%rbx
    jb worker_bad
    cmpq $2,%rbx
    ja worker_bad
    cmpq %rdi,%rbx
    jne worker_bad
    movabsq $0x5241545400000000,%rax
    orq %rbx,%rax
    cmpq %rax,%r12
    jne worker_bad
    notq %rax
    cmpq %rax,%r13
    jne worker_bad
    cmpq %r12,(%rsp)
    jne worker_bad
    leaq worker_counts(%rip),%rax
    incq (%rax,%rbx,8)
    pause
    jmp worker_loop
worker_bad:
    cli
    andq $-16,%rsp
    call worker_corruption
    ud2
.size worker_entry,.-worker_entry

.section .data,"aw",@progbits
.balign 8
.global gdt
gdt:
    .quad 0
    .quad 0x00af9a000000ffff
    .quad 0x00cf92000000ffff
    .quad 0x00cff2000000ffff /* ring 3 data, selector 0x1b */
    .quad 0x00affa000000ffff /* ring 3 code, selector 0x23 */
    .quad 0,0               /* 64-bit TSS descriptor, selector 0x28 */
gdt_end:
gdt_ptr:
    .word gdt_end-gdt-1
    .long gdt
.section .rodata,"a",@progbits
.balign 8
.global exception_stubs
exception_stubs:
    .quad isr0
    .quad isr1
    .quad isr2
    .quad isr3
    .quad isr4
    .quad isr5
    .quad isr6
    .quad isr7
    .quad isr8
    .quad isr9
    .quad isr10
    .quad isr11
    .quad isr12
    .quad isr13
    .quad isr14
    .quad isr15
    .quad isr16
    .quad isr17
    .quad isr18
    .quad isr19
    .quad isr20
    .quad isr21
    .quad isr22
    .quad isr23
    .quad isr24
    .quad isr25
    .quad isr26
    .quad isr27
    .quad isr28
    .quad isr29
    .quad isr30
    .quad isr31
    .quad isr32
    .quad isr36
    .quad isr39
    .quad isr47
    .quad isr255
.section .data,"aw",@progbits
.balign 4
mb_info: .long 0
.section .bss,"aw",@nobits
.balign 4096
page_tables:
pml4: .skip 4096
pdpt: .skip 4096
 .global pd
pd: .skip 4096
.balign 16
 .global stack_bottom,stack_top
stack_bottom: .skip 32768
stack_top:
.balign 16
.global user_kernel_stack,user_kernel_stack_top
user_kernel_stack: .skip 32768
user_kernel_stack_top:
.balign 8
user_return_rsp: .skip 8
syscall_user_rsp: .skip 8
.section .text.rattle,"ax",@progbits
.balign 16
.global rattle_transition
.type rattle_transition,@function
rattle_transition:
.incbin "transition.bin"
.size rattle_transition,.-rattle_transition

.balign 16
.global rattle_pick
.type rattle_pick,@function
rattle_pick:
.incbin "pick.bin"
.size rattle_pick,.-rattle_pick

.balign 16
.global rattle_admit
.type rattle_admit,@function
rattle_admit:
.incbin "admit.bin"
.size rattle_admit,.-rattle_admit

.section .text,"ax",@progbits
.code64
/* Called from the shell with maskable interrupts disabled.
   RDI=user entry, RSI=user stack, RDX=user CR3. */
.global enter_user
.type enter_user,@function
enter_user:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rsp,user_return_rsp(%rip)
    movq %rdx,%cr3
    pushq $0x1b
    pushq %rsi
    pushq $0x202
    pushq $0x23
    pushq %rdi
    /* Marshal three kernel-validated u64 arguments; clear all other GPRs. */
    xor %eax,%eax
    xor %ebx,%ebx
    movq %rcx,%rdi
    movq %r8,%rsi
    movq %r9,%rdx
    xor %ecx,%ecx
    xor %ebp,%ebp
    xor %r8d,%r8d
    xor %r9d,%r9d
    xor %r10d,%r10d
    xor %r11d,%r11d
    xor %r12d,%r12d
    xor %r13d,%r13d
    xor %r14d,%r14d
    xor %r15d,%r15d
    iretq
.size enter_user,.-enter_user
/* SYSCALL does not switch stacks by itself. SFMASK clears IF before LSTAR.
   Save user RSP without touching the user stack, then synthesize the same
   frame shape used by the IRQ bridge, and return via IRETQ (not SYSRET). */
.global syscall_entry
.type syscall_entry,@function
syscall_entry:
    movq %rsp,syscall_user_rsp(%rip)
    leaq user_kernel_stack_top(%rip),%rsp
    pushq $0x1b
    pushq syscall_user_rsp(%rip)
    pushq %r11
    pushq $0x23
    pushq %rcx
    pushq $0
    pushq $256
    jmp exception_common
.size syscall_entry,.-syscall_entry
/* Dispatcher returned NULL after restoring kernel CR3 and recording exit. */
user_leave:
    cli
    cld
    /* IA-32e interrupt entry from ring 3 sets SS to NULL. Unlike SYSCALL
       it does not install kernel SS. We return with RET rather than IRET,
       so restore the kernel data selectors explicitly before enabling IRQs. */
    movw %ss,%ax
    movw %ax,user_exit_ss(%rip)
    movw $0x10,%ax
    movw %ax,%ss
    movw %ax,%ds
    movw %ax,%es
    movw %ax,%fs
    movw %ax,%gs
    movq user_return_rsp(%rip),%rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .include "payloads.inc"
.section .note.GNU-stack,"",@progbits
GATE_SOURCE
    cat > "$src/kernel.c" <<'GATE_SOURCE'
#include <stdint.h>
#include <stddef.h>
#include "allocator.h"
#include "scheduler.h"
#include "serial_ring.h"
static inline void out8(uint16_t port,uint8_t v) { __asm__ volatile("outb %0,%1"::"a"(v),"Nd"(port)); }
static inline uint8_t in8(uint16_t port) { uint8_t v; __asm__ volatile("inb %1,%0":"=a"(v):"Nd"(port)); return v; }
static void uart_init(void) {
    out8(0x3f9,0); out8(0x3fb,0x80); out8(0x3f8,1); out8(0x3f9,0);
    out8(0x3fb,3); out8(0x3fa,0x07); out8(0x3fc,0x0b);
}
static void put_raw(char c) {
    while (!(in8(0x3fd)&0x20)) __asm__ volatile("pause");
    out8(0x3f8,(uint8_t)c);
}
static void put(char c) { if (c=='\n') put_raw('\r'); put_raw(c); }
static void print(const char *s) { while (*s) put(*s++); }
static inline void irq_off(void) { __asm__ volatile("cli":::"memory"); }
static inline void irq_on(void) { __asm__ volatile("sti":::"memory"); }
static struct ring rx;
static volatile uint64_t uart_irqs, uart_fallback;
static uint32_t seen_dropped;
// Called only from an interrupt gate (IF cleared). Bound work per IRQ.
static void receive_uart(void) {
    for (unsigned n=0;n<64;n++) {
        uint8_t status=in8(0x3fd);
        if (!(status&1)) break;
        uint8_t c=in8(0x3f8);
        if (status&0x1e) { if(rx.dropped!=UINT32_MAX) rx.dropped++; }
        else rx_push(&rx,c);
    }
}
static int getch(void) {
    for (;;) {
        irq_off();
        // Drop the current input line after an overrun; never execute truncated commands.
        if (rx.dropped!=seen_dropped) {
            seen_dropped=rx.dropped;
            rx.tail=rx.head;
            irq_on(); return -1;
        }
        int c=rx_pop(&rx);
        if(c>=0) { irq_on(); return c; }
        // STI's interrupt shadow makes sleep atomic against an arriving IRQ.
        __asm__ volatile("sti; hlt":::"memory");
    }
}
static void hex(uint64_t n) {
    const char *digits="0123456789abcdef";
    print("0x");
    for (int i=60;i>=0;i-=4) put(digits[(n>>i)&15]);
}
static void dec(uint64_t n) {
    char buf[20]; unsigned i=0;
    do { buf[i++]=(char)('0'+n%10); n/=10; } while(n);
    while(i) put(buf[--i]);
}
__attribute__((noreturn)) static void stop(uint32_t code) {
    irq_off();
    __asm__ volatile("outl %0,%1"::"a"(code),"Nd"((uint16_t)0xf4));
    for (;;) __asm__ volatile("cli; hlt");
}
__attribute__((noreturn)) static void fail(const char *s) {
    print("[FAIL] "); print(s); put('\n'); stop(0x11);
}
struct __attribute__((packed)) idt_entry { uint16_t lo,selector; uint8_t ist,attr; uint16_t mid; uint32_t hi,zero; };
struct __attribute__((packed)) idtr { uint16_t limit; uint64_t base; };
static struct idt_entry idt[256] __attribute__((aligned(16)));
extern const uintptr_t exception_stubs[37];
static volatile uint32_t traps, expect_fault;
static volatile uint32_t ready[TASKS]={1,0,0};
static uint32_t current;
static volatile uint64_t ticks, switches, task_ticks[TASKS];
volatile uint64_t worker_counts[TASKS];
static uint8_t worker_stacks[2][STACK_BYTES] __attribute__((aligned(16)));
static struct irq_frame *frames[TASKS];
extern void worker_entry(void);
extern uint8_t stack_bottom[],stack_top[];

__attribute__((noreturn)) void worker_corruption(void) {
    fail("Worker register or stack sentinel corrupted");
}
static int valid_frame(uint32_t id,struct irq_frame *f) {
    if(id>=TASKS || !f) return 0;
    uintptr_t lo=id==0?(uintptr_t)stack_bottom:(uintptr_t)worker_stacks[id-1]+8;
    uintptr_t hi=id==0?(uintptr_t)stack_top:(uintptr_t)worker_stacks[id-1]+STACK_BYTES;
    uintptr_t p=(uintptr_t)f;
    if(p<lo || p>hi-sizeof(*f)) return 0;
    if((uint16_t)f->cs!=8 || (uint16_t)f->ss!=0x10 || f->rsp<lo || f->rsp>hi || !(f->rflags&0x200)) return 0;
    if(id!=0 && *(uint64_t *)worker_stacks[id-1]!=GUARD) return 0;
    return 1;
}
static void eoi(void) { out8(0x20,0x20); }
#include "user_runtime.h"
struct irq_frame *interrupt_dispatch(struct irq_frame *f) {
    if((f->cs&3)==3) return user_interrupt(f);
    uint64_t vector=f->vector,error=f->error,rip=f->rip;
    if (vector==3) { traps++; return f; }
    if (vector==32) { // PIT IRQ0, 100 Hz.
        if(!valid_frame(current,f)) {
            print("[FRAME] task=");dec(current);print(" ptr=");hex((uintptr_t)f);
            print(" CS=");hex(f->cs);print(" SS=");hex(f->ss);
            print(" RSP=");hex(f->rsp);print(" RIP=");hex(f->rip);
            print(" FLAGS=");hex(f->rflags);put('\n');
            fail("Interrupted task frame invalid");
        }
        frames[current]=f;
        ticks++; task_ticks[current]++;
        // Timer fallback drains the 16550 if its IRQ was missed.
        if(in8(0x3fd)&1) { uart_fallback++; receive_uart(); }
        uint32_t next=checked_pick(current,ready[1],ready[2]);
        if(next>=TASKS || !valid_frame(next,frames[next])) fail("Scheduler selected invalid frame");
        if(next!=current) switches++;
        current=next;
        eoi();
        return frames[next];
    }
    if (vector==36) { uart_irqs++; receive_uart(); eoi(); return f; }
    // Spurious legacy PIC interrupts: acknowledge only when indicated by ISR.
    if (vector==39) { out8(0x20,0x0b); if(in8(0x20)&0x80) eoi(); return f; }
    if (vector==47) { out8(0xa0,0x0b); if(in8(0xa0)&0x80) out8(0xa0,0x20); eoi(); return f; }
    print("\n[KERNEL PANIC] CPU exception/IRQ "); dec(vector);
    print(" error="); hex(error); print(" RIP="); hex(rip);
    if (vector==14) {
        uint64_t cr2; __asm__ volatile("mov %%cr2,%0":"=r"(cr2));
        print(" CR2="); hex(cr2);
    }
    put('\n');
    if (expect_fault && vector==6) { print("[PASS] Deliberate invalid-opcode exception caught. Halting.\n"); stop(0x12); }
    stop(0x11);
}
static void idt_init(void) {
    for (unsigned i=0;i<256;i++) {
        unsigned slot=i<32?i:i==32?32:i==36?33:i==39?34:i==47?35:36;
        uintptr_t p=exception_stubs[slot];
        idt[i]=(struct idt_entry){(uint16_t)p,8,0,0x8e,(uint16_t)(p>>16),(uint32_t)(p>>32),0};
    }
    struct idtr ptr={sizeof(idt)-1,(uintptr_t)idt};
    __asm__ volatile("lidt %0"::"m"(ptr):"memory");
    out8(0x21,0xff); out8(0xa1,0xff);
}
static void io_wait(void) { out8(0x80,0); }
static void pic_write(uint16_t port,uint8_t n) { out8(port,n); io_wait(); }
static void drivers_init(void) {
    // 8259 PIC remap: hardware IRQs no longer overlap CPU exceptions.
    pic_write(0x20,0x11); pic_write(0xa0,0x11);
    pic_write(0x21,0x20); pic_write(0xa1,0x28);
    pic_write(0x21,0x04); pic_write(0xa1,0x02);
    pic_write(0x21,0x01); pic_write(0xa1,0x01);
    pic_write(0x21,0xff); pic_write(0xa1,0xff);
    // PIT channel zero mode 2: 1193182 / 11932 ~= 100 Hz.
    out8(0x43,0x34);
    out8(0x40,(uint8_t)11932); out8(0x40,(uint8_t)(11932>>8));
    // COM1 receive data interrupts; OUT2 is already set.
    out8(0x3f9,1);
    out8(0x21,0xee); // allow IRQ0 and IRQ4 only
}
static void scheduler_init(void) {
    for(uint32_t id=1;id<TASKS;id++)
        frames[id]=make_frame(worker_stacks[id-1],id,(uintptr_t)worker_entry);
}
static void wait_ticks(uint64_t n) {
    uint64_t start=ticks;
    while(ticks-start<n) __asm__ volatile("hlt":::"memory");
}
static int scheduler_test(void) {
    irq_off();
    uint32_t old1=ready[1],old2=ready[2];
    uint64_t a=worker_counts[1],b=worker_counts[2],t1=task_ticks[1],t2=task_ticks[2];
    ready[1]=ready[2]=1;
    irq_on();
    wait_ticks(12);
    irq_off();
    int ok=(worker_counts[1]>a && worker_counts[2]>b &&
            task_ticks[1]>=t1+2 && task_ticks[2]>=t2+2);
    a=worker_counts[1]; b=worker_counts[2];
    ready[1]=0;
    irq_on();
    wait_ticks(6);
    irq_off();
    ok=ok && worker_counts[1]==a && worker_counts[2]>b;
    a=worker_counts[1]; b=worker_counts[2];
    ready[2]=0;
    irq_on();
    wait_ticks(4);
    irq_off();
    ok=ok && worker_counts[1]==a && worker_counts[2]==b;
    // Resume the saved worker-1 context after it was paused, while 2 stays paused.
    ready[1]=1;
    irq_on();
    wait_ticks(6);
    irq_off();
    ok=ok && worker_counts[1]>a && worker_counts[2]==b;
    ready[1]=old1; ready[2]=old2;
    irq_on();
    return ok;
}
static void jobs(void) {
    uint64_t work[TASKS],run[TASKS],t,sw,irq,fall; uint32_t enabled[TASKS],dropped;
    irq_off();
    for(unsigned i=0;i<TASKS;i++) {work[i]=worker_counts[i];run[i]=task_ticks[i];enabled[i]=ready[i];}
    t=ticks;sw=switches;irq=uart_irqs;fall=uart_fallback;dropped=rx.dropped;
    irq_on();
    print("ID  STATE   TIMER TICKS   WORK ITERATIONS\n");
    for(unsigned i=0;i<TASKS;i++) {
        dec(i); print(i==0?"   SHELL   ":enabled[i]?"   READY   ":"   PAUSED  ");
        dec(run[i]); print("    "); if(i==0) print("-"); else dec(work[i]); put('\n');
    }
    print("Timer ticks: "); dec(t); print(" | switches: "); dec(sw);
    print(" | UART IRQs: "); dec(irq); print(" | UART timer drains: "); dec(fall);
    print(" | input dropped: "); dec(dropped); put('\n');
}
static int trap_test(void) {
    uint32_t prev=traps;
    __asm__ volatile("int3":::"memory");
    return traps==prev+1;
}
static int map_from_boot(uint32_t addr) {
    // Reject unexpected boot information rather than dereference arbitrary memory.
    if (addr<0x1000 || addr>0x200000-52) return 0;
    const uint8_t *p=(const uint8_t *)(uintptr_t)addr;
    uint32_t flags=rd32(p);
    if (!(flags&(1u<<6)) || ((flags&(1u<<3)) && rd32(p+20)!=0)) return 0;
    uint32_t len=rd32(p+44), map=rd32(p+48);
    if (map<0x1000 || map>=0x200000 || len>0x200000-map) return 0;
    return init_map((const uint8_t *)(uintptr_t)map,len);
}
static int eq(const char *a,const char *b) {
    while (*a && *a==*b) { a++; b++; }
    return *a==*b;
}
static int number(const char *s,uint32_t *v) {
    uint32_t n=0;
    if (!*s) return 0;
    while (*s) {
        if (*s<'0'||*s>'9') return 0;
        uint32_t d=(uint32_t)(*s++-'0');
        if(n>(UINT32_MAX-d)/10) return 0;
        n=n*10+d;
    }
    *v=n; return 1;
}
static int number64(const char *s,uint64_t *out) {
    if(!*s)return 0;
    uint64_t v=0;
    while(*s) {
        if(*s<'0'||*s>'9')return 0;
        unsigned d=(unsigned)(*s++-'0');
        if(v>(UINT64_MAX-d)/10)return 0;
        v=v*10+d;
    }
    *out=v;return 1;
}
static unsigned split(char *s,char **a) {
    unsigned n=0;
    while (*s) {
        while (*s==' '||*s=='\t') s++;
        if (!*s) break;
        if (n==5) return 6;
        a[n++]=s;
        while (*s && *s!=' ' && *s!='\t') s++;
        if (*s) *s++=0;
    }
    return n;
}
static void help(void) {
    print("help          Show commands\n"
          "mem           Physical page counts\n"
          "alloc         Reserve one zeroed 4 KiB page\n"
          "free PAGE     Release and scrub an allocated page\n"
          "write PAGE N  Write a decimal u32 into its first word\n"
          "read PAGE     Read its first word\n"
          "pages         List allocated page IDs (first 64)\n"
          "test          Exercise allocator (requires empty pool)\n"
          "start ID      Resume worker 1 or 2\n"
          "stop ID       Pause worker 1 or 2\n"
          "jobs          Task counters and driver statistics\n"
          "ticks         Hardware timer tick count (~100/s)\n"
          "sleep MS      Wait 1-10000 ms (timer driven)\n"
          "schedtest     Test preemption, pause and resume\n"
          "packages      Show exact admitted development reference\n"
          "run charge LIMIT USED UNITS   Run two checked leaves in ring 3\n"
          "run hello     Demonstrate ordinary ELF denial\n"
          "run forged    Demonstrate rehashed tamper denial\n"
          "run truncated Demonstrate missing bytes denial\n"
          "run lowgrant  Demonstrate insufficient grant denial\n"
          "gatetest      Retest gate and checked leaf calls\n"
          "strict        One-way lock: deny ALL userspace execution\n"
          "userstats     Gate, mappings and ring-3 entries\n"
          "trap          Trigger and recover from INT3\n"
          "fault         Trigger fatal invalid-opcode exception (exits VM)\n"
          "poweroff      Exit QEMU\n");
}
static void mem(void) {
    uint32_t free=count_state(FREE),used=count_state(USED);
    print("Usable pool: "); dec(free+used); print(" pages / "); dec((free+used)*4); print(" KiB\n");
    print("Free: "); dec(free); print(" | Allocated: "); dec(used);
    print(" | Unavailable in pool: "); dec(count_state(UNAVAILABLE)); put('\n');
}
static void describe(uint32_t p) {
    print("page "); dec(p); print(" physical="); hex((uint64_t)p*PAGE_SIZE);
}
static void command(char *line) {
    char *a[5]; unsigned n=split(line,a); uint32_t p,v;
    if (!n) return;
    if (n==1 && eq(a[0],"help")) help();
    else if (n==1 && eq(a[0],"mem")) mem();
    else if (n==1 && eq(a[0],"alloc")) {
        p=alloc_page(); if (!p) print("[DENY] Out of usable pages\n");
        else { print("[ALLOC] "); describe(p); put('\n'); }
    } else if (n==2 && eq(a[0],"free") && number(a[1],&p)) {
        if (!free_page(p)) print("[DENY] Not an allocated page\n");
        else { print("[FREE] "); describe(p); put('\n'); }
    } else if (n==2 && eq(a[0],"read") && number(a[1],&p)) {
        if (!allocated(p)) print("[DENY] Not an allocated page\n");
        else { print("value="); dec(page_words(p)[0]); put('\n'); }
    } else if (n==3 && eq(a[0],"write") && number(a[1],&p) && number(a[2],&v)) {
        if (!allocated(p)) print("[DENY] Not an allocated page\n");
        else { page_words(p)[0]=v; print("[OK] Wrote first word\n"); }
    } else if (n==1 && eq(a[0],"pages")) {
        unsigned shown=0;
        for (p=FIRST;p<LAST && shown<64;p++) if(allocated(p)) { describe(p); put('\n'); shown++; }
        print("Allocated total: "); dec(count_state(USED)); put('\n');
    } else if (n==1 && eq(a[0],"test")) {
        if (count_state(USED)) print("[DENY] Free all pages first\n");
        else if (!allocator_test()) fail("Allocator self-test");
        else print("[PASS] Allocator exhaustion, reuse, scrubbing and denial\n");
    } else if (n==2 && (eq(a[0],"start")||eq(a[0],"stop")) && number(a[1],&p)) {
        if(p<1 || p>=TASKS) print("[DENY] Worker ID must be 1 or 2\n");
        else { irq_off(); ready[p]=eq(a[0],"start"); irq_on();
               print(eq(a[0],"start")?"[START] Worker ":"[STOP] Worker "); dec(p); put('\n'); }
    } else if(n==1 && eq(a[0],"jobs")) jobs();
    else if(n==1 && eq(a[0],"ticks")) { print("Timer ticks: "); dec(ticks); put('\n'); }
    else if(n==2 && eq(a[0],"sleep") && number(a[1],&v)) {
        if(!v || v>10000) print("[DENY] 1-10000 milliseconds\n");
        else { wait_ticks((v+9)/10); print("[OK] Timer wait complete\n"); }
    } else if(n==1 && eq(a[0],"schedtest")) {
        if(!scheduler_test()) fail("Preemptive scheduling test");
        print("[PASS] Both workers preempted; pause/resume verified\n");
    } else if(n==1 && eq(a[0],"packages")) {
        print("resource-reference.rpk | development-only | SHA-256 ");print(RPK_ID);put('\n');
        print("Allowed code: exact charge_status and charge_after leaves; 2 frames per invocation\n");
    } else if(n==5 && eq(a[0],"run") && eq(a[1],"charge")) {
        uint64_t limit,used,units,status,after;
        if(!number64(a[2],&limit)||!number64(a[3],&used)||!number64(a[4],&units))
            print("[DENY] Use unsigned 64-bit decimal inputs\n");
        else if(charge(limit,used,units,&status,&after)) {
            print("[RETURN] status=");dec(status);print(" after=");dec(after);put('\n');
            print("[PASS] Both exact leaves completed; frames reclaimed\n");
        }
    } else if(n==2 && eq(a[0],"run")) {
        uint64_t v;
        if(eq(a[1],"hello"))run_candidate(raw_elf_start,((size_t)((uintptr_t)raw_elf_end-(uintptr_t)raw_elf_start)),1,2,0,0,0,0,&v);
        else if(eq(a[1],"forged"))run_candidate(forged_package,RPK_SIZE,1,2,0,0,0,0,&v);
        else if(eq(a[1],"truncated"))run_candidate(rpk_start,package_size()-1,1,2,0,0,0,0,&v);
        else if(eq(a[1],"lowgrant"))run_candidate(rpk_start,package_size(),1,1,0,0,0,0,&v);
        else print("[DENY] No matching admitted profile; try run charge LIMIT USED UNITS\n");
    } else if(n==1 && eq(a[0],"gatetest")) {
        if(!gate_test())fail("Admission gate self-test");
    } else if(n==1 && eq(a[0],"strict")) {
        active_mode=0;
        print("[LOCKED] Strict admission mode: no current package has complete machine evidence. No unlock in this boot.\n");
    } else if(n==1 && eq(a[0],"userstats")) user_stats();
    else if (n==1 && eq(a[0],"trap")) {
        if (!trap_test()) fail("INT3 recovery");
        print("[PASS] Breakpoint handled; execution resumed\n");
    } else if (n==1 && eq(a[0],"fault")) {
        print("Triggering deliberate UD2; expect kernel panic and VM exit.\n");
        expect_fault=1;
        __asm__ volatile("ud2":::"memory");
        fail("UD2 unexpectedly returned");
    } else if (n==1 && (eq(a[0],"poweroff")||eq(a[0],"exit"))) {
        print("RattleOS shutdown.\n"); stop(0x10);
    } else print("Invalid command. Type help.\n");
}
static void shell(void) {
    char line[96]; unsigned n=0; int overflow=0, previous_cr=0;
    print("rattleos# ");
    for (;;) {
        int c=getch();
        if(c<0) { overflow=1; continue; }
        if (c=='\n' && previous_cr) { previous_cr=0; continue; }
        previous_cr=(c=='\r');
        if (c=='\r'||c=='\n') {
            put('\n'); line[n]=0;
            if (overflow) print("Command too long.\n"); else command(line);
            n=0; overflow=0; print("rattleos# ");
        } else if (c==8||c==127) {
            if (n && !overflow) { n--; print("\b \b"); }
        } else if (c>=32 && c<=126) {
            if (!overflow && n<sizeof(line)-1) { line[n++]=c; put(c); }
            else overflow=1;
        }
    }
}
void kernel_main(uint32_t boot_info) {
    uart_init();
    print("\n====================================\n"
          " RattleOS 0.0.8 - Verified admission lab\n"
          " x86-64 | no Linux | offline | development\n"
          "====================================\n");
    uint32_t lo,hi;
    __asm__ volatile("rdmsr":"=a"(lo),"=d"(hi):"c"(0xc0000080u));
    (void)hi;
    if (!(lo&0x400)) fail("CPU not in long mode");
    print("[PASS] CPU in 64-bit long mode\n");
    idt_init();
    if (!trap_test()) fail("IDT breakpoint");
    print("[PASS] IDT installed; INT3 exception returned safely\n");
    print("Multiboot info: "); hex(boot_info); put('\n');
    if (!map_from_boot(boot_info)) fail("Invalid or missing Multiboot memory map");
    print("[PASS] Validated boot memory map; kernel and low RAM excluded\n");
    if (!allocator_test()) fail("Physical frame allocator");
    print("[PASS] Rattle-controlled physical allocator: exhaustion, bounds, reuse, double-free denial and zeroing\n");
    mem();
    scheduler_init();
    print("[BOOT] Enabling PIC, PIT 100 Hz and COM1 receive IRQs...\n");
    drivers_init();
    irq_on();
    if(!scheduler_test()) fail("Preemption and pause test");
    print("[PASS] Hardware timer interrupts and preemptive context switching\n");
    print("[PASS] Independent worker stacks, register guards, pause and resume\n");
    jobs();
    irq_off();
    if(!user_arch_init()) fail("CPU lacks SYSCALL or NX support");
    irq_on();
    print("[PASS] Ring-3 GDT, TSS, SYSCALL MSRs and NX configured\n");
    print("[BOOT] Verifying admission decisions before enabling executable mappings...\n");
    prepare_forgery();
    if(!exact_package(rpk_start,package_size()))fail("Bundled package identity");
    print("[PASS] Exact proof-replayed RPK identity checked in kernel\n");
    if(!gate_test())fail("Proof-based admission gate");
    print("[PASS] Mandatory gate for all ring-3 execution; legacy ELF loader removed\n");
    user_stats();
    print("Type help. Development reference only; strict mode denies all current packages.\n");
    shell();
    fail("Shell returned");
}
GATE_SOURCE
    cat > "$src/payloads.inc" <<'GATE_SOURCE'
.section .rodata,"a",@progbits
.balign 16
.global rpk_start,rpk_end
rpk_start: .incbin "reference.rpk"
rpk_end:
.global raw_elf_start,raw_elf_end
raw_elf_start: .incbin "hello.elf"
raw_elf_end:
GATE_SOURCE
    cat > "$src/export_gate.py" <<'GATE_SOURCE'
import hashlib, struct, sys
from pathlib import Path

def symbol(path, name, machine, bits):
    b=Path(path).read_bytes()
    ident=b[:16]
    if ident[:4]!=b'\x7fELF' or ident[4]!=(2 if bits==64 else 1) or ident[5]!=1:
        raise ValueError("Unexpected ELF class or endianness")
    if bits==64:
        h=struct.unpack_from('<16sHHIQQQIHHHHHH',b)
        shfmt='<IIQQQQIIQQ'
        symfmt='<IBBHQQ'
    else:
        h=struct.unpack_from('<16sHHIIIIIHHHHHH',b)
        shfmt='<IIIIIIIIII'
        symfmt='<IIIBBH'
    if h[2]!=machine: raise ValueError("Unexpected ELF machine")
    shoff,shentsize,shnum=h[6],h[11],h[12]
    if shentsize!=struct.calcsize(shfmt) or not shnum:
        raise ValueError("Unexpected section header table")
    sections=[struct.unpack_from(shfmt,b,shoff+i*shentsize) for i in range(shnum)]
    matches=[]
    for sec in sections:
        if sec[1]!=2:continue # SHT_SYMTAB
        strings=sections[sec[6]]
        st=b[strings[4]:strings[4]+strings[5]]
        ent=sec[9]
        if ent!=struct.calcsize(symfmt):raise ValueError("Unexpected symbol entry size")
        for off in range(sec[4],sec[4]+sec[5],ent):
            fields=struct.unpack_from(symfmt,b,off)
            if bits==64: n,info,other,index,value,size=fields
            else: n,value,size,info,other,index=fields
            end=st.find(b'\0',n)
            if end<0 or st[n:end]!=name.encode():continue
            if info&15!=2 or index>=len(sections):raise ValueError("Symbol must be a defined function")
            text=sections[index]
            if not text[2]&4: raise ValueError("Symbol section is not executable")
            delta=value-text[3]
            if delta<0 or delta+size>text[5]:raise ValueError("Function outside its section")
            code=b[text[4]+delta:text[4]+delta+size]
            if len(code)!=size:raise ValueError("Truncated function")
            matches.append(code)
    if len(matches)!=1:raise ValueError(f"Expected exactly one symbol {name}, got {len(matches)}")
    return matches[0]


WANT=bytes.fromhex("83ff01740333c0c383fe01740333c0c383fa02730333c0c3b801000000c3")
if sys.argv[1]=="extract":
    code=symbol(sys.argv[2],"gatecore::admit",62,64)
    if code!=WANT:raise SystemExit("Admission leaf differs from audited bytes")
    Path(sys.argv[3]).write_bytes(code)
elif sys.argv[1]=="verify":
    code=symbol(sys.argv[2],"rattle_admit",3,32)
    if code!=WANT:raise SystemExit("Final kernel gate differs from audited bytes")
else:
    raise SystemExit("Unknown action")
print("[PASS] Exact proved admission leaf:",hashlib.sha256(code).hexdigest())
GATE_SOURCE
    cat > "$src/native.S" <<'GATE_SOURCE'
.text
.global rattle_admit
.type rattle_admit,@function
rattle_admit: .incbin "admit.bin"
.size rattle_admit,.-rattle_admit
.global ref_status
.type ref_status,@function
ref_status: .incbin "reference.rpk",278149,39
.size ref_status,.-ref_status
.global ref_after
.type ref_after,@function
ref_after: .incbin "reference.rpk",278197,37
.size ref_after,.-ref_after
.section .rodata,"a",@progbits
.global rpk_start,rpk_end,raw_elf_start,raw_elf_end
rpk_start: .incbin "reference.rpk"
rpk_end:
raw_elf_start: .incbin "hello.elf"
raw_elf_end:
.section .note.GNU-stack,"",@progbits
GATE_SOURCE
    cat > "$src/native-test.c" <<'GATE_SOURCE'
#include "gate_identity.h"
extern const uint8_t rpk_start[],rpk_end[],raw_elf_start[],raw_elf_end[];
extern uint32_t ref_status(uint64_t,uint64_t,uint64_t);
extern uint64_t ref_after(uint64_t,uint64_t,uint64_t);
static uint8_t forged[RPK_SIZE];
int main(void) {
    // Independent SHA-256 known-answer cases (empty, "abc", 56-byte padding).
    static const uint8_t empty[32]={0xe3,0xb0,0xc4,0x42,0x98,0xfc,0x1c,0x14,0x9a,0xfb,0xf4,0xc8,0x99,0x6f,0xb9,0x24,0x27,0xae,0x41,0xe4,0x64,0x9b,0x93,0x4c,0xa4,0x95,0x99,0x1b,0x78,0x52,0xb8,0x55};
    static const uint8_t abc[32]={0xba,0x78,0x16,0xbf,0x8f,0x01,0xcf,0xea,0x41,0x41,0x40,0xde,0x5d,0xae,0x22,0x23,0xb0,0x03,0x61,0xa3,0x96,0x17,0x7a,0x9c,0xb4,0x10,0xff,0x61,0xf2,0x00,0x15,0xad};
    static const uint8_t pad[32]={0x24,0x8d,0x6a,0x61,0xd2,0x06,0x38,0xb8,0xe5,0xc0,0x26,0x93,0x0c,0x3e,0x60,0x39,0xa3,0x3c,0xe4,0x59,0x64,0xff,0x21,0x67,0xf6,0xec,0xed,0xd4,0x19,0xdb,0x06,0xc1};
    uint8_t h[32];
    sha256((const uint8_t *)"",0,h);if(!bytes_equal(h,empty,32))return 1;
    sha256((const uint8_t *)"abc",3,h);if(!bytes_equal(h,abc,32))return 2;
    sha256((const uint8_t *)"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq",56,h);if(!bytes_equal(h,pad,32))return 3;
    static const uint32_t e[]={0,1,2,3,7,UINT32_MAX};
    for(unsigned m=0;m<6;m++)for(unsigned i=0;i<6;i++)for(unsigned g=0;g<6;g++) {
        uint32_t expected=e[m]==1&&e[i]==1&&e[g]>=2;
        if(rattle_admit(e[m],e[i],e[g])!=expected)return 4;
    }
    for(uint32_t m=0;m<64;m++)for(uint32_t i=0;i<64;i++)for(uint32_t g=0;g<64;g++) {
        uint32_t expected=m==1&&i==1&&g>=2;
        if(rattle_admit(m,i,g)!=expected)return 5;
    }
    if(((size_t)((uintptr_t)rpk_end-(uintptr_t)rpk_start))!=RPK_SIZE || !gate_decision(rpk_start,RPK_SIZE,1,2))return 6;
    if(gate_decision(rpk_start,RPK_SIZE,0,2)||gate_decision(rpk_start,RPK_SIZE,1,1)||
       gate_decision(rpk_start,RPK_SIZE-1,1,2)||gate_decision(raw_elf_start,((size_t)((uintptr_t)raw_elf_end-(uintptr_t)raw_elf_start)),1,2))return 7;
    for(size_t i=0;i<RPK_SIZE;i++)forged[i]=rpk_start[i];
    forged[FORGE_BYTE_OFF]^=1;
    if(gate_decision(forged,RPK_SIZE,1,2))return 8;
    for(unsigned i=0;i<64;i++)forged[FORGE_DIGEST_OFF+i]=forged_digest[i];
    if(gate_decision(forged,RPK_SIZE,1,2))return 9;
    if(ref_status(100,20,30)!=0||ref_after(100,20,30)!=50)return 10;
    if(ref_status(100,20,81)!=3||ref_after(100,20,81)!=20)return 11;
    if(ref_status(UINT64_MAX,UINT64_MAX-1,2)!=3||ref_after(UINT64_MAX,UINT64_MAX-1,2)!=UINT64_MAX-1)return 12;
    return 0;
}
GATE_SOURCE
    cat > "$src/start.S" <<'GATE_SOURCE'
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
GATE_SOURCE
    cat > "$src/verify_image.py" <<'GATE_SOURCE'
"""Check final Multiboot ELF contains the replayed package and raw deny fixture."""
import struct,sys,hashlib
from pathlib import Path
p=Path(sys.argv[1]);b=p.read_bytes()
h=struct.unpack_from('<16sHHIIIIIHHHHHH',b)
assert h[0][:6]==b'\x7fELF\x01\x01' and h[2]==3
sections=[struct.unpack_from('<IIIIIIIIII',b,h[6]+i*h[11]) for i in range(h[12])]
symbols={}
for sec in sections:
    if sec[1]!=2:continue
    stsec=sections[sec[6]];strings=b[stsec[4]:stsec[4]+stsec[5]]
    for i in range(sec[4],sec[4]+sec[5],sec[9]):
        name,val,size,info,other,index=struct.unpack_from('<IIIBBH',b,i)
        if index>=len(sections):continue
        end=strings.find(b'\0',name)
        symbols[strings[name:end].decode()]=(val,index)
for name,file in [('rpk','reference.rpk'),('raw_elf','hello.elf')]:
    lo,idx=symbols[name+'_start'];hi,j=symbols[name+'_end']
    assert idx==j and hi>=lo
    sec=sections[idx]
    assert sec[3]<=lo<=hi<=sec[3]+sec[5]
    actual=b[sec[4]+lo-sec[3]:sec[4]+hi-sec[3]]
    want=(p.parent/file).read_bytes()
    assert actual==want,name
    print('[PASS] Final image contains exact',file,hashlib.sha256(want).hexdigest())
assert "rattle_user_range" not in symbols and "elf_hello_start" not in symbols
assert symbols["__kernel_end"][0]<=0x200000
GATE_SOURCE
    cat > "$src/admission-design.md" <<'GATE_STANDARD'
# RattleOS milestone 12 — mandatory admission gate (development lab)

## Goal

Remove the old unchecked ELF execution path. The kernel must deny a user
execution request before creating any executable user mapping unless the
local gate approves the exact input. The reference development profile is
not a claim of RCS-1 trusted mode, which remains unavailable.

## Fixed approved reference

Before building the new boot image, the host independently replays the
milestone 11 package's proof and reproduces its theorem and full Linux ELF,
using the pinned RPK verifier and toolchain. The builder then accepts only
this RPK identity:

    c75c191ed4f72429ad49e3bb9c39d5c4b81ea92db7c28b6cf0bd667661dae046

The full package is included in kernel supervisor-only memory. Its two
audited position-independent Rattle leaf functions, charge_status and
charge_after, are the only permissible user code in this profile. They are
copied directly from the exact package at fixed, audited offsets, not from
a separate unchecked executable. Linux startup/runtime and generic ELF
mapping are not supported in this image.

The kernel computes SHA-256 of a bounded candidate snapshot before any
executable mapping. The supplied package cannot choose a proof flag,
identity, entry address, offset, target, grant, or admission profile.
An actual new package requires a new proof and trusted profile;
self-consistent hashes alone cannot authorize it.

## Admission theorem

The Rattle function admit(mode,identity,grant) returns 1 precisely when
mode = 1, identity = 1 and grant >= 2, and otherwise returns 0.
All arguments are u32; the theorem proves result range, strict-mode
denial, sufficiency and necessity for approval and totality. Mode 1 is the
explicit reference development mode; mode 0 is strict. Identity is computed
by the kernel from the exact package digest, not supplied by the request.
Grant is the minimum of the requested quota and available physical frames.
The gate consumes two user frames per invocation (one code, one stack).
These are not complete RCS-1 system resource contracts.

The checked Rattle verdict is compiled with fuel=0 and fixed stack/table
reservations. Only the exact audited 30-byte register-only admission leaf
is extracted; the builder checks those bytes again in the final kernel.
The C hash adapter, boot, and kernel are still part of the trusted test
harness, not themselves mechanically verified.

## Mapping and execution

Single vCPU, interrupts disabled from identity check through copy/seal.
Only after the gate decision succeeds does the kernel allocate two
pages, initially user-writable and NX. The selected leaf's bytes are
copied directly from the admitted snapshot and compared again. The code
PTE is switched to user read/execute (not writable); the stack remains
writable/NX. The kernel enters ring 3 at the fixed leaf entry, with only
the three arguments in registers. No Linux runtime or user trampoline is
injected. Kernel mappings remain supervisor-only, including the direct
physical aliases. The code page's unused zero padding is not a separately
certified instruction entry point.

The function returns by RET to an unmapped sentinel, recognized only when
the user-mode instruction-fetch fault, RIP, CR2 and resulting stack pointer
all match the expected return. The kernel captures the full 64-bit RAX
value, switches back to kernel CR3, restores segment state, releases/scrubs
the frames and verifies accounting. All syscalls and other unexpected
faults terminate the invocation; PIT budget limits it to 100 timer ticks.
The timer limit is a runtime mechanism under the VM's clock assumptions,
not a formally proved real-time bound.

## Tests

Host: three standard SHA-256 known-answer vectors; package identity and
tampered/rehashed package rejection; 262,360 Rattle decision tests
(64^3 plus six boundary values cubed); native tests of exact packaged
resource leaves; final linked symbol, embedded package and loaded segments
checked against their inputs.

Guest: boot performs five real gate denial requests (strict, raw ELF,
truncation, rehashed mutation, insufficient quota), verifies that neither
admitted entry count, executable mapping count nor used frames changed,
then calls the exact two Rattle leaves on seven pairs of boundary cases
(14 calls). Mapping permission, completion, kernel return and reclamation
checks run on each call. These guest tests must be observed in QEMU;
the assistant's workspace lacks QEMU, so live guest behavior is not yet
confirmed there.

Shell:
- packages — show the pinned package ID and profile.
- run charge LIMIT USED UNITS — execute the two leaves; report status and after.
- run hello / forged / truncated / lowgrant — real negative gate requests.
- gatetest — repeat tests.
- userstats — mode, denied requests, executable mappings, entries, faults, timeouts.
- strict — irreversible lock for the current boot; all user execution denied.
- poweroff — exit the offline VM.

## Remaining trust and scope

This is an independent development image, not a general-purpose package
loader, verified boot, or verified kernel. The runtime uses an exact
build-time proof-replayed allowlist, not an on-guest AnTT checker. It only
loads known leaf slices and has no external package input/filesystem yet.
SHA-256 implementation, C/assembly loader, kernel scheduler and allocator
adapters, machine semantics and root of trust still require proofs and
refinement. The current development kernel and its built-in test code are
not held out as fully RCS-1 verified. Strict mode is a denial lock, not a
certified OS state. There is no unproved generic userspace execution option
in this image. Keep it offline in QEMU; prior images remain untouched.
GATE_STANDARD

    box() {
        nice -n 10 "$bwrap_bin" --unshare-all --die-with-parent --new-session --clearenv --cap-drop ALL \
            --ro-bind "$tools" /tool --ro-bind "$src" /probe --ro-bind "$repo" /src \
            --bind "$out" /out --proc /proc --dev /dev --tmpfs /tmp --setenv HOME /tmp --chdir /tmp -- "$@"
    }
    logic=()
    while IFS= read -r arg; do logic+=(--logic "$arg"); done < "$out/logic.args"
    rm -f "$out/gate.theorem" "$out/gate-linux" "$out/admit.bin" "$out/native-test" "$out/kernel.elf" "$out/kernel64.elf"
    echo "Proving the admission decision (2 threads)..."
    time box /tool/rattle theorem --threads 2 --crate-name gatecore --output /out/gate.theorem \
        --logic-hashes /out/logic.hashes "${logic[@]}" --antt Lib.antt=/probe/Lib.antt /probe/main.rt
    echo "Generating verified admission verdict..."
    time box /tool/rattle verdict --fuel 0 --threads 2 --crate-name gatecore --output /out/gate-linux \
        --logic-hashes /out/logic.hashes "${logic[@]}" --stack-size 1048576 --table-space 1048576 /out/gate.theorem
    box /out/gate-linux || fail "Admission verdict smoke test."
    python3 "$src/export_gate.py" extract "$out/gate-linux" "$out/admit.bin"
    python3 "$src/export_allocator.py" extract "$sandbox/output/kernel8/page-linux" "$out/transition.bin"
    python3 "$src/export_scheduler.py" extract "$sandbox/output/kernel9/sched-linux" "$out/pick.bin"
    python3 "$src/prepare_package.py" "$out/reference.rpk" "$src/package_id.h"
    cp "$oldout/hello.elf" "$out/hello.elf"
    src="$(cd "$src" && pwd)"; out="$(cd "$out" && pwd)"
    (
        cd "$out"
        gcc -c "$src/native.S" -o native.o
        gcc -O2 -Wall -Wextra -Werror -ffreestanding -fno-builtin -fno-stack-protector -fcf-protection=none \
            -nostdlib -static -no-pie -Wl,-z,noexecstack "$src/native-test.c" "$src/start.S" native.o -o native-test
    )
    box /out/native-test || fail "Native gate/identity tests failed."
    echo "[PASS] Three SHA-256 vectors, 262360 policy cases, raw/rehashed/strict/grant denials, exact leaf calls."
    (
        cd "$out"
        as --64 -I "$src" "$src/boot.S" -o boot.o
        gcc -c -O2 -Wall -Wextra -Werror -ffreestanding -fno-builtin -fno-tree-loop-distribute-patterns \
            -fno-pic -fno-pie -fno-stack-protector -fno-asynchronous-unwind-tables -fno-unwind-tables \
            -fcf-protection=none -m64 -mno-red-zone -mgeneral-regs-only "$src/kernel.c" -o kernel.o
        ld -m elf_x86_64 -T "$src/boot.ld" -o kernel64.elf boot.o kernel.o
        objcopy -O elf32-i386 kernel64.elf kernel.elf
    )
    python3 "$src/export_gate.py" verify "$out/kernel.elf"
    python3 "$src/export_allocator.py" verify "$out/kernel.elf"
    python3 "$src/export_scheduler.py" verify "$out/kernel.elf"
    python3 "$src/verify_load.py" "$out/kernel64.elf" "$out/kernel.elf"
    python3 "$src/verify_image.py" "$out/kernel.elf"
    cp "$out/kernel.elf" "$image.tmp"
    mv "$image.tmp" "$image"
    sha256sum "$image" > "$image.sha256"
    cp "$src/admission-design.md" "$lab/admission-design.md"
    echo "Created $image. Prior kernel images untouched."
fi
[[ "$mode" == --build-only ]] && exit 0
[[ -r "$image" && -r "$image.sha256" ]] || fail "Build the admission kernel first."
sha256sum -c "$image.sha256" || fail "Kernel image hash mismatch."
accel="${RATTLEOS_ACCEL:-auto}"
if [[ "$accel" == auto ]]; then
    if [[ -r /dev/kvm && -w /dev/kvm ]]; then accel=kvm; else accel=tcg; fi
fi
case "$accel" in kvm) cpu=host ;; tcg) cpu=max ;; *) fail "RATTLEOS_ACCEL must be auto, kvm, or tcg" ;; esac
echo "Booting RattleOS 0.0.8 admission lab (64 MiB, 1 vCPU, $accel)."
echo "Emergency QEMU exit: Ctrl-a then x."
rc=0
qemu-system-x86_64 -machine q35 -accel "$accel" -cpu "$cpu" -smp 1 -m 64M \
    -kernel "$image" -nic none -no-reboot -nographic \
    -device isa-debug-exit,iobase=0xf4,iosize=0x04 || rc=$?
case "$rc" in
    33) echo "[PASS] Admission lab shut down through the success port." ;;
    37) echo "[PASS] Deliberate kernel exception test halted through the test port." ;;
    35) fail "Admission lab reported a kernel failure or unexpected exception." ;;
    0) echo "QEMU exited without an explicit kernel success code." ;;
    *) echo "QEMU exited with status $rc" >&2; exit "$rc" ;;
esac
