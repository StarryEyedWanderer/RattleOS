#!/usr/bin/env bash
# RattleOS milestone 10A: limited Linux x86-64 ABI and ring-3 ELF loader.
# Verified leaves govern page-state, scheduling and user buffer range decisions; kernel and ELF parser are trusted.
# No Linux in the guest. No host disks, network, passthrough, or root privileges.
set -euo pipefail
mode="${1:-}"
case "$mode" in ""|--build-only|--boot-only) ;; *) echo "Usage: bash $0 [--build-only|--boot-only]" >&2; exit 2 ;; esac
sandbox="${RATTLE_SANDBOX:-$HOME/src/rattle-sandbox}"
repo="${RATTLE_REPO:-$HOME/src/rattle}"
lab="${RATTLEOS_DIR:-$HOME/src/rattleos-lab}"
src="$sandbox/experiment/kernel10"
out="$sandbox/output/kernel10"
tools="$sandbox/rattle-x86_64-unknown-linux-musl"
image="$lab/rattleos-abi.elf"
bwrap_bin="${BWRAP:-bwrap}"
fail() { echo "ERROR: $*" >&2; exit 1; }
if [[ "$mode" != "--build-only" ]]; then
    command -v qemu-system-x86_64 >/dev/null || fail "Missing QEMU."
fi
if [[ "$mode" != "--boot-only" ]]; then
    for cmd in gcc as ld objcopy python3 "$bwrap_bin" nice sha256sum; do
        command -v "$cmd" >/dev/null || fail "Missing $cmd."
    done
    [[ -x "$tools/rattle" ]] || fail "Missing Rattle compiler: $tools/rattle"
    [[ -d "$repo/rattle/build/call-table/src" ]] || fail "Missing Rattle call table."
    compiler_sha=f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0
    printf '%s  %s\n' "$compiler_sha" "$tools/rattle" | sha256sum -c - || fail "Compiler differs from the audited Rattle build."
    for name in logic.args logic.hashes; do
        [[ -r "$sandbox/output/kernel9/$name" ]] || fail "Missing milestone 9 output: $name"
    done
    [[ -r "$sandbox/output/kernel8/page-linux" ]] || fail "Complete milestone 8 first (missing verified allocator verdict)."
    [[ -r "$sandbox/output/kernel9/sched-linux" ]] || fail "Complete milestone 9 first (missing verified scheduler verdict)."
    mkdir -p "$src" "$out" "$lab"
    cp "$sandbox/output/kernel9/logic.args" "$sandbox/output/kernel9/logic.hashes" "$out/"
    echo "Building RattleOS 0.0.7 Linux ABI lab."
    cat > "$src/main.rt" <<'RATTLE_SOURCE'
// Bounded Linux write buffer, natural-number specification (no wrapping).
#[inline(never)]
#[total]
pub fn user_range(addr: u64, len: u64) -> u32
    ensures range { result ≤ 1 }
    ensures safe { (result ≡ 1) → (1073741824 ≤ addr) × (addr < 1075838976) × (len ≤ 4096) × (addr + len ≤ 1075838976) }
    ensures complete { ((1073741824 ≤ addr) × (addr < 1075838976) × (len ≤ 4096) × (addr + len ≤ 1075838976)) → result ≡ 1 }
{
    if addr < 1073741824 { return 0; }
    if addr >= 1075838976 { return 0; }
    if len > 4096 { return 0; }
    if len > 1075838976 - addr { return 0; }
    1
}
fn main() -> u8 {
    if user_range(1073741824,4096)!=1 {return 1;}
    if user_range(1075838975,1)!=1 {return 2;}
    if user_range(1075838975,2)!=0 {return 3;}
    if user_range(1073741823,1)!=0 {return 4;}
    if user_range(1073741824,4294967295)!=0 {return 5;}
    if user_range(18446744073709551615,1)!=0 {return 6;}
    0
}
RATTLE_SOURCE
    cat > "$src/Lib.antt" <<'RATTLE_SOURCE'
from RattleGenerated.Prelude use ThisTarget
mod proofs ⦃this_target : ThisTarget⦄ where
use Rattle.abicore.crate.needs as needs

pub user_range {𝓁} : needs.user_range-needs {𝓁}
user_range = record {
  returns-then-addr-lt1073741824-clause-range = λ known. grind_qf;
  returns-then-addr-lt1073741824-clause-safe = λ known. λ allowed. grind_qf;
  returns-then-addr-lt1073741824-clause-complete = λ known. λ allowed. grind_qf;
  returns-then-addr-ge1075838976-clause-range = λ known. grind_qf;
  returns-then-addr-ge1075838976-clause-safe = λ known. λ allowed. grind_qf;
  returns-then-addr-ge1075838976-clause-complete = λ known. λ allowed. grind_qf;
  returns-then-len-gt4096-clause-range = λ known. grind_qf;
  returns-then-len-gt4096-clause-safe = λ known. λ allowed. grind_qf;
  returns-then-len-gt4096-clause-complete = λ known. λ allowed. grind_qf;
  overflow_sub-addr = λ known. grind_qf;
  returns-then-len-addr-clause-range = λ known. grind_qf;
  returns-then-len-addr-clause-safe = λ known. λ allowed. grind_qf;
  returns-then-len-addr-clause-complete = λ known. λ allowed. grind_qf;
  returns-clause-range = λ known. grind_qf;
  returns-clause-safe = λ known. λ allowed. grind_qf;
  returns-clause-complete = λ known. λ allowed. grind_qf;
}
RATTLE_SOURCE
    cat > "$src/export_allocator.py" <<'RATTLE_SOURCE'
# Deliberately narrow freestanding linker bridge: accept only the audited
# register-only leaf emitted by this pinned Rattle version (fuel=0 verdict).
import hashlib, struct, sys
from pathlib import Path

APPROVED = bytes.fromhex("81ff00020000730333c0c381ff00100000720333c0c385f6750b83fa017506b801000000c383fe01750b83fa027506b802000000c333c0c3")
APPROVED_SHA = "fe526168303f0d4cdf5a4b0b9bda71fc2826796466df890ef47f1de429f20024"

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

def approved(code):
    if code!=APPROVED or hashlib.sha256(code).hexdigest()!=APPROVED_SHA:
        raise SystemExit("Refusing unaudited or changed machine code: "+hashlib.sha256(code).hexdigest())

if sys.argv[1]=='extract':
    code=symbol(sys.argv[2],'pagecore::transition',62,64)
    approved(code)
    Path(sys.argv[3]).write_bytes(code)
    print(f"[PASS] Extracted the exact audited {len(code)}-byte leaf from the verified Linux verdict.")
    print("Leaf SHA-256:",APPROVED_SHA)
elif sys.argv[1]=='verify':
    approved(symbol(sys.argv[2],'rattle_transition',3,32))
    elf=Path(sys.argv[2]).read_bytes()
    # Multiboot v1 header must be wholly inside the first 8192 file bytes, aligned.
    magic=struct.pack('<I',0x1badb002)
    found=False
    for off in range(0,min(8192,len(elf))-11,4):
        if elf[off:off+4]==magic:
            a,b,c=struct.unpack_from('<III',elf,off)
            if (a+b+c)&0xffffffff==0:found=True;break
    if not found:raise SystemExit("Missing valid Multiboot header")
    print("[PASS] Freestanding ELF contains the identical approved leaf and valid Multiboot header.")
else:raise SystemExit("Usage: export_leaf.py extract ELF OUTPUT | verify BOOT_ELF")
RATTLE_SOURCE
    cat > "$src/export_scheduler.py" <<'RATTLE_SOURCE'
# Deliberately narrow freestanding linker bridge: accept only the audited
# register-only leaf emitted by this pinned Rattle version (fuel=0 verdict).
import hashlib, struct, sys
from pathlib import Path

APPROVED = bytes.fromhex("85ff751983fe017506b801000000c383fa017506b802000000c333c0c383ff01750b83fa017506b802000000c333c0c3")
APPROVED_SHA = "19604bce240bc453b14c7b3f09505b97c8a17d26af1d45fca7d2880506e1c6f5"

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

def approved(code):
    if code!=APPROVED or hashlib.sha256(code).hexdigest()!=APPROVED_SHA:
        raise SystemExit("Refusing unaudited or changed machine code: "+hashlib.sha256(code).hexdigest())

if sys.argv[1]=='extract':
    code=symbol(sys.argv[2],'schedcore::pick',62,64)
    approved(code)
    Path(sys.argv[3]).write_bytes(code)
    print(f"[PASS] Extracted the exact audited {len(code)}-byte leaf from the verified Linux verdict.")
    print("Leaf SHA-256:",APPROVED_SHA)
elif sys.argv[1]=='verify':
    approved(symbol(sys.argv[2],'rattle_pick',3,32))
    elf=Path(sys.argv[2]).read_bytes()
    # Multiboot v1 header must be wholly inside the first 8192 file bytes, aligned.
    magic=struct.pack('<I',0x1badb002)
    found=False
    for off in range(0,min(8192,len(elf))-11,4):
        if elf[off:off+4]==magic:
            a,b,c=struct.unpack_from('<III',elf,off)
            if (a+b+c)&0xffffffff==0:found=True;break
    if not found:raise SystemExit("Missing valid Multiboot header")
    print("[PASS] Freestanding ELF contains the identical approved leaf and valid Multiboot header.")
else:raise SystemExit("Usage: export_leaf.py extract ELF OUTPUT | verify BOOT_ELF")
RATTLE_SOURCE
    cat > "$src/export_range.py" <<'RATTLE_SOURCE'
# Deliberately narrow freestanding linker bridge: accept only the audited
# register-only leaf emitted by this pinned Rattle version (fuel=0 verdict).
import hashlib, struct, sys
from pathlib import Path

APPROVED = bytes.fromhex("4881ff00000040730333c0c34881ff00002040720333c0c34881fe00100000760333c0c3b900002040482bcf483bf1760333c0c3b801000000c3")
APPROVED_SHA = "f005cc3f70c151f43c87bbb4cb9480e01b7bfa31c5426cc800ba6f0e6a5b6765"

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

def approved(code):
    if code!=APPROVED or hashlib.sha256(code).hexdigest()!=APPROVED_SHA:
        raise SystemExit("Refusing unaudited or changed machine code: "+hashlib.sha256(code).hexdigest())

if sys.argv[1]=='extract':
    code=symbol(sys.argv[2],'abicore::user_range',62,64)
    approved(code)
    Path(sys.argv[3]).write_bytes(code)
    print(f"[PASS] Extracted the exact audited {len(code)}-byte leaf from the verified Linux verdict.")
    print("Leaf SHA-256:",APPROVED_SHA)
elif sys.argv[1]=='verify':
    approved(symbol(sys.argv[2],'rattle_user_range',3,32))
    elf=Path(sys.argv[2]).read_bytes()
    # Multiboot v1 header must be wholly inside the first 8192 file bytes, aligned.
    magic=struct.pack('<I',0x1badb002)
    found=False
    for off in range(0,min(8192,len(elf))-11,4):
        if elf[off:off+4]==magic:
            a,b,c=struct.unpack_from('<III',elf,off)
            if (a+b+c)&0xffffffff==0:found=True;break
    if not found:raise SystemExit("Missing valid Multiboot header")
    print("[PASS] Freestanding ELF contains the identical approved leaf and valid Multiboot header.")
else:raise SystemExit("Usage: export_leaf.py extract ELF OUTPUT | verify BOOT_ELF")
RATTLE_SOURCE
    cat > "$src/allocator.h" <<'RATTLE_SOURCE'
#ifndef ALLOCATOR_H
#define ALLOCATOR_H
#include <stdint.h>
#define FIRST 512u
#define LAST 4096u
#define PAGE_SIZE 4096u
#define FREE 0u
#define USED 1u
#define UNAVAILABLE 2u
#define ALLOC 1u
#define RELEASE 2u
extern uint32_t rattle_transition(uint32_t page, uint32_t state, uint32_t op);
static uint8_t states[LAST];
#ifdef HOST_TEST
static uint32_t mock_ram[LAST-FIRST][PAGE_SIZE/4];
#endif
static volatile uint32_t *page_words(uint32_t p) {
#ifdef HOST_TEST
    return mock_ram[p-FIRST];
#else
    return (volatile uint32_t *)(uintptr_t)((uint64_t)p*PAGE_SIZE);
#endif
}
static uint32_t rd32(const uint8_t *s) {
    return (uint32_t)s[0] | ((uint32_t)s[1]<<8) | ((uint32_t)s[2]<<16) | ((uint32_t)s[3]<<24);
}
static uint64_t rd64(const uint8_t *s) {
    return (uint64_t)rd32(s) | ((uint64_t)rd32(s+4)<<32);
}
// Two passes: mark wholly usable pages, then exclude every overlapping non-RAM
// descriptor, regardless of record order. All errors invalidate the entire pool.
static int init_map(const uint8_t *m, uint32_t length) {
    for (uint32_t p=0;p<LAST;p++) states[p]=UNAVAILABLE;
    if (!m || !length || length>65536) return 0;
    for (unsigned pass=0;pass<2;pass++) {
        for (uint32_t pos=0;pos<length;) {
            if (length-pos<4) goto invalid;
            uint32_t size=rd32(m+pos);
            if (size<20 || size>length-pos-4) goto invalid;
            const uint8_t *s=m+pos+4;
            uint64_t base=rd64(s), span=rd64(s+8), end=base+span;
            uint32_t type=rd32(s+16);
            if (end<base) goto invalid;
            if (span && ((pass==0 && type==1) || (pass==1 && type!=1))) {
                for (uint32_t p=FIRST;p<LAST;p++) {
                    uint64_t start=(uint64_t)p*PAGE_SIZE, stop=start+PAGE_SIZE;
                    if (pass==0 && start>=base && stop<=end) states[p]=FREE;
                    if (pass==1 && start<end && stop>base) states[p]=UNAVAILABLE;
                }
            }
            pos+=size+4;
        }
    }
    return 1;
invalid:
    for (uint32_t p=0;p<LAST;p++) states[p]=UNAVAILABLE;
    return 0;
}
static uint32_t count_state(uint8_t state) {
    uint32_t count=0;
    for (uint32_t p=FIRST;p<LAST;p++) if (states[p]==state) count++;
    return count;
}
static int allocated(uint32_t p) { return p>=FIRST && p<LAST && states[p]==USED; }
static int change_page(uint32_t p,uint32_t op) {
    if (p<FIRST || p>=LAST) return 0; // never index out of bounds
    uint32_t old=states[p];
    uint32_t answer=rattle_transition(p,old,op);
    if (!((op==ALLOC && old==FREE && answer==1) ||
          (op==RELEASE && old==USED && answer==2))) return 0;
    volatile uint32_t *ram=page_words(p);
    for (uint32_t i=0;i<PAGE_SIZE/4;i++) ram[i]=0;
    states[p]=(op==ALLOC)?USED:FREE;
    return 1;
}
static uint32_t alloc_page(void) {
    for (uint32_t p=FIRST;p<LAST;p++) if (states[p]==FREE && change_page(p,ALLOC)) return p;
    return 0;
}
static int free_page(uint32_t p) { return change_page(p,RELEASE); }
// Requires a clean pool. Exercises every usable frame and the failure paths.
static int allocator_test(void) {
    if (count_state(USED)) return 0;
    uint32_t available=count_state(FREE);
    if (available<2) return 0;
    uint32_t first=alloc_page(),second=alloc_page();
    if (!first || !second || first==second || !allocated(first) || !allocated(second)) return 0;
    if (change_page(first,ALLOC) || free_page(0) || free_page(LAST) || free_page(UINT32_MAX)) return 0;
    page_words(first)[0]=0x52415454u; page_words(first)[1023]=0x4c454f53u;
    if (page_words(first)[0]!=0x52415454u || page_words(first)[1023]!=0x4c454f53u ||
        page_words(second)[0]!=0) return 0;
    if (!free_page(first) || free_page(first) || allocated(first)) return 0;
    if (alloc_page()!=first || page_words(first)[0] || page_words(first)[1023]) return 0;
    if (!free_page(first) || !free_page(second)) return 0;
    // Exhaust the actual pool, then release it; each page is visited exactly once.
    for (uint32_t p=FIRST;p<LAST;p++)
        if (states[p]==FREE && !change_page(p,ALLOC)) return 0;
    if (count_state(USED)!=available || count_state(FREE) || alloc_page()!=0) return 0;
    // Check different frame endpoints simultaneously to detect accidental aliasing.
    for (uint32_t p=FIRST;p<LAST;p++) if (states[p]==USED) {
        if (page_words(p)[0] || page_words(p)[1023]) return 0;
        page_words(p)[0]=p^0x52415454u;
        page_words(p)[1023]=p^0x4c454f53u;
    }
    for (uint32_t p=FIRST;p<LAST;p++) if (states[p]==USED) {
        if (page_words(p)[0]!=(p^0x52415454u) ||
            page_words(p)[1023]!=(p^0x4c454f53u)) return 0;
    }
    for (uint32_t p=FIRST;p<LAST;p++)
        if (states[p]==USED && !free_page(p)) return 0;
    return count_state(FREE)==available && count_state(USED)==0;
}
#endif
RATTLE_SOURCE
    cat > "$src/scheduler.h" <<'RATTLE_SOURCE'
#ifndef SCHEDULER_H
#define SCHEDULER_H
#include <stdint.h>
#include <stddef.h>
#define TASKS 3u
#define STACK_BYTES 16384u
#define GUARD 0x631a9dbe52415454ull
// Layout of stack immediately after interrupt stubs save 15 general registers.
// Long mode interrupt frames include the saved SS:RSP even at the same CPL.
struct irq_frame {
    uint64_t r15,r14,r13,r12,r11,r10,r9,r8,rbp,rdi,rsi,rdx,rcx,rbx,rax;
    uint64_t vector,error,rip,cs,rflags,rsp,ss;
};
_Static_assert(sizeof(struct irq_frame)==176,"interrupt frame size");
_Static_assert(offsetof(struct irq_frame,vector)==120,"interrupt vector offset");
_Static_assert(offsetof(struct irq_frame,rip)==136,"interrupt RIP offset");
_Static_assert(offsetof(struct irq_frame,rsp)==160,"interrupt RSP offset");
extern uint32_t rattle_pick(uint32_t current,uint32_t ready1,uint32_t ready2);
// Initialize a fresh kernel-only context. RSP is SysV-aligned at function entry.
// It has a reserved word at the top for the worker's stack sentinel.
static inline struct irq_frame *make_frame(uint8_t *stack,uint32_t id,uintptr_t entry) {
    uintptr_t top=((uintptr_t)stack+STACK_BYTES)&~(uintptr_t)15;
    uintptr_t initial_rsp=top-8;
    struct irq_frame *f=(struct irq_frame *)(initial_rsp-sizeof *f);
    for(size_t i=0;i<sizeof *f;i++) ((uint8_t *)f)[i]=0;
    *(uint64_t *)stack=GUARD;
    *(uint64_t *)initial_rsp=0;
    f->rdi=id; f->rip=entry; f->cs=8; f->rflags=0x202; f->rsp=initial_rsp; f->ss=0x10;
    return f;
}
// Bounds-check before using a frame selected by Rattle. Slot 0 is always ready.
static inline uint32_t checked_pick(uint32_t current,uint32_t ready1,uint32_t ready2) {
    if(current>=TASKS || ready1>1 || ready2>1) return UINT32_MAX;
    uint32_t next=rattle_pick(current,ready1,ready2);
    if(next>=TASKS || (next==1 && !ready1) || (next==2 && !ready2)) return UINT32_MAX;
    return next;
}
#endif
RATTLE_SOURCE
    cat > "$src/serial_ring.h" <<'RATTLE_SOURCE'
#ifndef SERIAL_RING_H
#define SERIAL_RING_H
#include <stdint.h>
#define RX_SIZE 1024u
struct ring {
    uint32_t head,tail,dropped;
    uint8_t data[RX_SIZE];
};
static inline void rx_push(struct ring *r,uint8_t c) {
    uint32_t next=(r->head+1)&(RX_SIZE-1);
    if(next==r->tail) { if(r->dropped!=UINT32_MAX) r->dropped++; return; }
    r->data[r->head]=c;
    r->head=next;
}
static inline int rx_pop(struct ring *r) {
    if(r->head==r->tail) return -1;
    int c=r->data[r->tail];
    r->tail=(r->tail+1)&(RX_SIZE-1);
    return c;
}
#endif
RATTLE_SOURCE
    cat > "$src/elf_loader.h" <<'RATTLE_SOURCE'
#ifndef ELF_LOADER_H
#define ELF_LOADER_H
#include <stddef.h>
#include <stdint.h>
#define USER_BASE 0x40000000ull
#define USER_TOP  0x40200000ull
#define USER_STACK_LO (USER_TOP-4*4096ull)
#define USER_IMAGE_END (USER_STACK_LO-4096ull)
#define USER_PAGES 512u
#define MAX_SEGMENTS 16u
#define ELF_X 1u
#define ELF_W 2u
#define ELF_R 4u
struct elf_segment { uint64_t offset,addr,filesz,memsz; uint32_t flags; };
struct elf_plan { struct elf_segment segments[MAX_SEGMENTS]; uint32_t count; uint64_t entry; };
static inline uint16_t elf16(const uint8_t *p) {return (uint16_t)p[0]|((uint16_t)p[1]<<8);}
static inline uint32_t elf32(const uint8_t *p) {return (uint32_t)elf16(p)|((uint32_t)elf16(p+2)<<16);}
static inline uint64_t elf64(const uint8_t *p) {return (uint64_t)elf32(p)|((uint64_t)elf32(p+4)<<32);}
static inline int elf_plan(const uint8_t *b,size_t n,struct elf_plan *out) {
    if(n<64 || b[0]!=0x7f || b[1]!='E' || b[2]!='L' || b[3]!='F' ||
       b[4]!=2 || b[5]!=1 || b[6]!=1 || elf16(b+16)!=2 || elf16(b+18)!=62 ||
       elf32(b+20)!=1 || elf16(b+52)!=64 || elf16(b+54)!=56) return 0;
    uint64_t phoff=elf64(b+32),entry=elf64(b+24);
    uint32_t phnum=elf16(b+56);
    if(!phnum || phnum>32 || phoff<64 || phoff>n || (uint64_t)phnum*56>n-phoff) return 0;
    out->count=0; out->entry=entry;
    int entry_ok=0;
    for(uint32_t i=0;i<phnum;i++) {
        const uint8_t *p=b+phoff+(uint64_t)i*56;
        uint32_t type=elf32(p),flags=elf32(p+4);
        if(type==2 || type==3 || type==7) return 0; // PT_DYNAMIC, PT_INTERP, PT_TLS
        if(type==0x6474e551u && (flags&ELF_X)) return 0; // executable stack
        if(type!=1) continue;
        uint64_t offset=elf64(p+8),addr=elf64(p+16),filesz=elf64(p+32),memsz=elf64(p+40),align=elf64(p+48);
        if(!memsz || filesz>memsz || offset>n || filesz>n-offset ||
           addr<USER_BASE || addr>=USER_IMAGE_END || memsz>USER_IMAGE_END-addr ||
           (flags&~7u) || !(flags&ELF_R) || ((flags&ELF_W)&&(flags&ELF_X)) ||
           ((addr^offset)&4095) || (align>1 && ((align&(align-1)) || ((addr^offset)&(align-1)))) ||
           out->count>=MAX_SEGMENTS) return 0;
        uint64_t start=addr&~4095ull,end=(addr+memsz+4095)&~4095ull;
        for(uint32_t j=0;j<out->count;j++) {
            const struct elf_segment *s=&out->segments[j];
            uint64_t lo=s->addr&~4095ull,hi=(s->addr+s->memsz+4095)&~4095ull;
            if(start<hi && end>lo) return 0; // no permission ambiguity/shared page
        }
        out->segments[out->count++]=(struct elf_segment){offset,addr,filesz,memsz,flags};
        if((flags&ELF_X) && entry>=addr && entry-addr<filesz) entry_ok=1;
    }
    return out->count && entry_ok;
}
#endif
RATTLE_SOURCE
    cat > "$src/user_runtime.h" <<'RATTLE_SOURCE'
#ifndef USER_RUNTIME_H
#define USER_RUNTIME_H
#include "elf_loader.h"
extern uint32_t rattle_user_range(uint64_t addr,uint64_t len);
extern uint64_t gdt[],pd[];
extern uint8_t user_kernel_stack[],user_kernel_stack_top[];
extern void enter_user(uint64_t entry,uint64_t sp,uint64_t cr3);
extern void syscall_entry(void);
extern const uint8_t elf_hello_start[],elf_hello_end[],elf_read_start[],elf_read_end[];
extern const uint8_t elf_write_start[],elf_write_end[],elf_io_start[],elf_io_end[];
extern const uint8_t elf_spin_start[],elf_spin_end[],elf_nx_start[],elf_nx_end[];
struct user_program { const char *name; const uint8_t *start,*end; };
static const struct user_program programs[]={
    {"hello",elf_hello_start,elf_hello_end},{"read-kernel",elf_read_start,elf_read_end},
    {"write-code",elf_write_start,elf_write_end},{"port-io",elf_io_start,elf_io_end},
    {"spin",elf_spin_start,elf_spin_end},{"nx-stack",elf_nx_start,elf_nx_end}
};
#define PROGRAM_COUNT (sizeof(programs)/sizeof(programs[0]))
#define EXITED 1u
#define FAULTED 2u
#define TIMEOUT 3u
#define LOAD_FAILED 4u
#define USER_BUDGET 100u // approximately one second of PIT time
#define PTE_P 1ull
#define PTE_W 2ull
#define PTE_U 4ull
#define PTE_NX (1ull<<63)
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
static uint32_t user_kind,user_code;
static uint64_t user_fault_addr,user_fault_error;
static uint64_t user_syscalls,user_runs,user_faults,user_timeouts;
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
static int user_map(uint32_t p,uint32_t flags) {
    if(p>=USER_PAGES || user_phys[p] || ((flags&ELF_W)&&(flags&ELF_X))) return 0;
    uint32_t phys=alloc_page();
    if(!phys) return 0;
    user_phys[p]=phys;
    user_pt[p]=(uint64_t)phys*4096|PTE_P|PTE_U|
        ((flags&ELF_W)?PTE_W:0)|((flags&ELF_X)?0:PTE_NX);
    return 1;
}
static void user_release(void) {
    for(unsigned i=0;i<USER_PAGES;i++) if(user_phys[i]) {
        if(!free_page(user_phys[i])) fail("User frame release");
        user_phys[i]=0;user_pt[i]=0;
    }
}
static volatile uint8_t *user_alias(uint64_t addr) {
    if(addr<USER_BASE||addr>=USER_TOP) return 0;
    uint32_t p=(uint32_t)((addr-USER_BASE)>>12),phys=user_phys[p];
    if(!phys || !allocated(phys)) return 0;
    return (volatile uint8_t *)page_words(phys)+(addr&4095);
}
static int copy_to_user(uint64_t addr,const uint8_t *src,size_t n) {
    for(size_t i=0;i<n;i++) {
        volatile uint8_t *dst=user_alias(addr+i);
        if(!dst) return 0;
        *dst=src[i];
    }
    return 1;
}
static int user_load(const struct user_program *p,uint64_t *entry,uint64_t *sp) {
    struct elf_plan plan;
    if(!elf_plan(p->start,(size_t)(p->end-p->start),&plan)) return 0;
    for(uint32_t i=0;i<plan.count;i++) {
        const struct elf_segment *s=&plan.segments[i];
        uint32_t first=(uint32_t)((s->addr-USER_BASE)>>12);
        uint32_t end=(uint32_t)((s->addr-USER_BASE+s->memsz+4095)>>12);
        for(uint32_t j=first;j<end;j++) if(!user_map(j,s->flags)) return 0;
        if(!copy_to_user(s->addr,p->start+s->offset,(size_t)s->filesz)) return 0;
    }
    for(uint32_t i=(uint32_t)((USER_STACK_LO-USER_BASE)>>12);i<USER_PAGES;i++)
        if(!user_map(i,ELF_R|ELF_W)) return 0;
    // Minimal Linux ABI startup stack: argc, argv, envp, AT_PAGESZ, AT_ENTRY, AT_NULL.
    uint64_t arg=USER_TOP-32;
    size_t n=0;while(p->name[n])n++;
    if(n>=32 || !copy_to_user(arg,(const uint8_t *)p->name,n+1)) return 0;
    uint64_t words[]={1,arg,0,0,6,4096,9,plan.entry,0,0};
    *sp=USER_TOP-128;
    if(!copy_to_user(*sp,(const uint8_t *)words,sizeof(words))) return 0;
    *entry=plan.entry;
    return 1;
}
static int user_buffer(uint64_t addr,uint64_t len) {
    if(rattle_user_range(addr,len)!=1) return 0;
    if(!len) return 1;
    uint32_t first=(uint32_t)((addr-USER_BASE)>>12);
    uint32_t last=(uint32_t)((addr+len-1-USER_BASE)>>12);
    // Check every page before emitting any bytes, including cross-page buffers.
    for(uint32_t i=first;i<=last;i++)
        if(!user_phys[i] || !allocated(user_phys[i]) || (user_pt[i]&(PTE_P|PTE_U))!=(PTE_P|PTE_U)) return 0;
    return 1;
}
static struct irq_frame *finish_user(uint32_t kind,uint32_t code) {
    user_kind=kind;user_code=code;
    if(kind==FAULTED) user_faults++;
    if(kind==TIMEOUT) user_timeouts++;
    user_active=0;
    __asm__ volatile("mov %0,%%cr3"::"r"(kernel_cr3):"memory");
    return 0; // assembly resumes the original shell stack
}
static struct irq_frame *user_syscall(struct irq_frame *f) {
    user_syscalls++;
    switch(f->rax) {
    case 1: // Linux x86-64 write(fd,buf,len)
        if(f->rdi!=1 && f->rdi!=2) {f->rax=(uint64_t)-9ll;break;}
        if(!f->rdx) {f->rax=0;break;}
        if(f->rdx>4096) {f->rax=(uint64_t)-22ll;break;}
        if(!user_buffer(f->rsi,f->rdx)) {f->rax=(uint64_t)-14ll;break;}
        for(uint64_t i=0;i<f->rdx;i++) put_raw((char)*user_alias(f->rsi+i));
        f->rax=f->rdx;break;
    case 39: f->rax=100;break; // getpid (single synthetic process)
    case 60: case 231: return finish_user(EXITED,(uint32_t)(f->rdi&255));
    default: f->rax=(uint64_t)-38ll;break; // ENOSYS
    }
    return f;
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
    case 256:
        if(ticks-user_started>=USER_BUDGET) return finish_user(TIMEOUT,0);
        if(!user_syscall(f)) return 0;
        break;
    default:
        user_fault_error=f->error;user_fault_addr=0;
        print("[USER FAULT] vector=");dec(f->vector);print(" error=");hex(f->error);print(" RIP=");hex(f->rip);
        if(f->vector==14) {uint64_t cr2;__asm__ volatile("mov %%cr2,%0":"=r"(cr2));user_fault_addr=cr2;print(" CR2=");hex(cr2);}
        put('\n');
        return finish_user(FAULTED,(uint32_t)f->vector);
    }
    if(f->rip<USER_BASE || f->rip>=USER_TOP || f->rsp<USER_STACK_LO || f->rsp>USER_TOP)
        return finish_user(FAULTED,13);
    f->rflags=(f->rflags&0xcd5ull)|0x202ull; // arithmetic/DF only, IF on, no IOPL/NT/TF
    return f;
}
static int run_elf(unsigned id) {
    if(id>=PROGRAM_COUNT) return 0;
    const struct user_program *p=&programs[id];
    uint32_t before=count_state(USED),old1,old2;
    irq_off();
    old1=ready[1];old2=ready[2];ready[1]=ready[2]=0;
    user_tables_init();
    uint64_t entry,sp;
    user_kind=LOAD_FAILED;user_code=0;user_fault_addr=user_fault_error=0;
    if(user_load(p,&entry,&sp)) {
        print("[EXEC] ");print(p->name);print(" entry=");hex(entry);put('\n');
        user_runs++;user_active=1;user_started=ticks;
        enter_user(entry,sp,(uintptr_t)user_pml4); // CPU returns here only on exit/fault/timeout
        if(user_active) fail("Unexpected user return");
    }
    user_release();
    if(count_state(USED)!=before) fail("ELF page accounting");
    ready[1]=old1;ready[2]=old2;
    irq_on();
    if(user_kind==EXITED) {print("[EXIT] status=");dec(user_code);put('\n');}
    else if(user_kind==FAULTED) {print("[KILLED] user exception ");dec(user_code);put('\n');}
    else if(user_kind==TIMEOUT) print("[KILLED] user timer budget exhausted\n");
    else print("[DENY] unsupported ELF or insufficient memory\n");
    print("[PASS] Process memory reclaimed; shell resumed\n");
    return user_kind!=LOAD_FAILED;
}
static int abi_test(void) {
    if(!run_elf(0)||user_kind!=EXITED||user_code!=42) return 0;
    if(!run_elf(1)||user_kind!=FAULTED||user_code!=14||user_fault_addr!=0x100000||(user_fault_error&7)!=5) return 0;
    if(!run_elf(2)||user_kind!=FAULTED||user_code!=14||user_fault_addr<USER_BASE||
       user_fault_addr>=USER_IMAGE_END||(user_fault_error&7)!=7) return 0;
    if(!run_elf(3)||user_kind!=FAULTED||user_code!=13||user_fault_error!=0) return 0;
    if(!run_elf(5)||user_kind!=FAULTED||user_code!=14||user_fault_addr<USER_STACK_LO||
       user_fault_addr>=USER_TOP||(user_fault_error&0x15)!=0x15) return 0;
    if(!run_elf(4)||user_kind!=TIMEOUT) return 0;
    return 1;
}
static void user_stats(void) {
    print("User runs: ");dec(user_runs);print(" | syscalls: ");dec(user_syscalls);
    print(" | user faults: ");dec(user_faults);print(" | budget kills: ");dec(user_timeouts);put('\n');
}
#endif
RATTLE_SOURCE
    cat > "$src/boot.S" <<'RATTLE_SOURCE'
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
.global rattle_user_range
.type rattle_user_range,@function
rattle_user_range:
.incbin "range.bin"
.size rattle_user_range,.-rattle_user_range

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
    /* Initial Linux process registers are zero, not leaked kernel registers. */
    xor %eax,%eax
    xor %ebx,%ebx
    xor %ecx,%ecx
    xor %edx,%edx
    xor %esi,%esi
    xor %edi,%edi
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
RATTLE_SOURCE
    cat > "$src/restore.inc" <<'RATTLE_SOURCE'
    movq %rax,%rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %r11
    popq %r10
    popq %r9
    popq %r8
    popq %rbp
    popq %rdi
    popq %rsi
    popq %rdx
    popq %rcx
    popq %rbx
    popq %rax
    addq $16,%rsp
    iretq
RATTLE_SOURCE
    cat > "$src/payloads.inc" <<'RATTLE_SOURCE'
.section .rodata,"a",@progbits
.balign 16
.global elf_hello_start,elf_hello_end
elf_hello_start: .incbin "hello.elf"
elf_hello_end:
.global elf_read_start,elf_read_end
elf_read_start: .incbin "probe1.elf"
elf_read_end:
.global elf_write_start,elf_write_end
elf_write_start: .incbin "probe2.elf"
elf_write_end:
.global elf_io_start,elf_io_end
elf_io_start: .incbin "probe3.elf"
elf_io_end:
.global elf_spin_start,elf_spin_end
elf_spin_start: .incbin "probe4.elf"
elf_spin_end:
.global elf_nx_start,elf_nx_end
elf_nx_start: .incbin "probe5.elf"
elf_nx_end:
RATTLE_SOURCE
    cat > "$src/boot.ld" <<'RATTLE_SOURCE'
OUTPUT_FORMAT(elf64-x86-64)
OUTPUT_ARCH(i386:x86-64)
ENTRY(_start)
PHDRS {
    text PT_LOAD FLAGS(5);
    data PT_LOAD FLAGS(6);
}
SECTIONS {
    . = 0x100000;
    .multiboot ALIGN(4) : { KEEP(*(.multiboot)) } :text
    .text ALIGN(16) : { *(.text.boot) *(.text.rattle) *(.text*) } :text
    .rodata ALIGN(16) : { *(.rodata*) } :text
    .data ALIGN(4096) : { *(.data*) } :data
    .bss ALIGN(4096) (NOLOAD) : { *(.bss*) *(COMMON) } :data
    __kernel_end = .;
    ASSERT(__kernel_end <= 0x200000, "Boot harness overlaps page pool")
    /DISCARD/ : { *(.note*) *(.eh_frame*) *(.comment*) }
}
RATTLE_SOURCE
    cat > "$src/kernel.c" <<'RATTLE_SOURCE'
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
        if(!valid_frame(current,f)) fail("Interrupted task frame invalid");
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
static unsigned split(char *s,char **a) {
    unsigned n=0;
    while (*s) {
        while (*s==' '||*s=='\t') s++;
        if (!*s) break;
        if (n==4) return 5;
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
          "elfs          List bundled static Linux executables/probes\n"
          "run NAME      Execute a bundled ELF in ring 3\n"
          "abitest       Retest ELF, syscalls, ring-3 protection and timeout\n"
          "userstats     Show user process statistics\n"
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
    char *a[4]; unsigned n=split(line,a); uint32_t p,v;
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
    } else if(n==1 && eq(a[0],"elfs")) {
        for(unsigned i=0;i<PROGRAM_COUNT;i++) {print(programs[i].name);put('\n');}
    } else if(n==2 && eq(a[0],"run")) {
        unsigned i=0;for(;i<PROGRAM_COUNT;i++) if(eq(a[1],programs[i].name)) break;
        if(i==PROGRAM_COUNT) print("[DENY] Unknown bundled ELF\n"); else run_elf(i);
    } else if(n==1 && eq(a[0],"abitest")) {
        if(!abi_test()) fail("Linux ABI self-test");
        print("[PASS] Linux ABI and user isolation probes\n");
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
          " RattleOS 0.0.7 - Linux ABI lab\n"
          " x86-64 | no Linux | offline\n"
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
    print("[BOOT] Testing standard Linux ELF image and hardware isolation...\n");
    if(!abi_test()) fail("Linux ABI self-test");
    print("[PASS] Linux ELF execution, system calls, user faults, timer kill and frame reclamation\n");
    user_stats();
    print("Type help for commands. Workers are paused after the boot test.\n");
    shell();
    fail("Shell returned");
}
RATTLE_SOURCE
    cat > "$src/hello.c" <<'RATTLE_SOURCE'
#include <stdint.h>
#include <stddef.h>
static volatile uint32_t bss_word;
static volatile uint32_t data_word=0x12345678u;
static long sys3(long n,long a,long b,long c) {
    long r;
    __asm__ volatile("syscall":"=a"(r):"a"(n),"D"(a),"S"(b),"d"(c):"rcx","r11","memory");
    return r;
}
static int message(const char *p,size_t n) {return sys3(1,1,(long)p,(long)n)==(long)n;}
#define SAY(s) message(s,sizeof(s)-1)
int hello_main(const uintptr_t *initial_stack) {
    if(initial_stack[0]!=1 || !initial_stack[1] || !*(const char *)initial_stack[1] || initial_stack[2]!=0) return 1;
    if(bss_word!=0 || data_word!=0x12345678u) return 2;
    bss_word=0xABCDEFu; data_word=7;
    if(bss_word!=0xABCDEFu || data_word!=7) return 3;
    if(!SAY("Hello from an ordinary statically linked Linux ELF!\r\n")) return 4;
    if(sys3(39,0,0,0)<=0) return 5;  // getpid
    if(sys3(1,1,0,1)!=-14) return 6; // EFAULT
    if(sys3(1,1,0x40100000,1)!=-14) return 7; // in window but unmapped
    if(sys3(1,9,(long)"x",1)!=-9) return 8; // EBADF
    if(sys3(0x7fffffff,0,0,0)!=-38) return 9; // ENOSYS
    if(!SAY("[user] initial stack, BSS, data, getpid and syscall errors OK\r\n")) return 10;
    return 42;
}
RATTLE_SOURCE
    cat > "$src/linux-start.S" <<'RATTLE_SOURCE'
.text
.global _start
.type _start,@function
_start:
    mov %rsp,%rdi
    andq $-16,%rsp
    call hello_main
    mov %eax,%edi
    mov $60,%eax
    syscall
    ud2
.section .note.GNU-stack,"",@progbits
RATTLE_SOURCE
    cat > "$src/probe.S" <<'RATTLE_SOURCE'
.text
.global _start
.type _start,@function
_start:
.if PROBE == 1
    /* Attempt to read supervisor-only memory (kernel's physical identity map). */
    mov $0x100000,%eax
    mov (%rax),%rax
.elseif PROBE == 2
    /* Attempt to modify an executable read-only page. */
    lea _start(%rip),%rax
    movb $0,(%rax)
.elseif PROBE == 3
    /* Attempt privileged port I/O. TSS has no accessible I/O bitmap. */
    xor %eax,%eax
    outb %al,$0x80
.elseif PROBE == 4
1:  pause
    jmp 1b
.elseif PROBE == 5
    /* Attempt execution from a non-executable (NX) stack. */
    sub $16,%rsp
    movb $0xc3,(%rsp)
    call *%rsp
.endif
    /* Reaching this path means the protection probe unexpectedly did not fault. */
    mov $99,%edi
    mov $60,%eax
    syscall
    ud2
.section .note.GNU-stack,"",@progbits
RATTLE_SOURCE
    cat > "$src/native-range.S" <<'RATTLE_SOURCE'
.text
.balign 16
.global rattle_user_range
.type rattle_user_range,@function
rattle_user_range:
.incbin "range.bin"
.size rattle_user_range,.-rattle_user_range
.include "payloads.inc"
.section .note.GNU-stack,"",@progbits
RATTLE_SOURCE
    cat > "$src/abi-test.c" <<'RATTLE_SOURCE'
#include "elf_loader.h"
extern uint32_t rattle_user_range(uint64_t,uint64_t);
extern const uint8_t elf_hello_start[],elf_hello_end[],elf_read_start[],elf_read_end[];
extern const uint8_t elf_write_start[],elf_write_end[],elf_io_start[],elf_io_end[];
extern const uint8_t elf_spin_start[],elf_spin_end[],elf_nx_start[],elf_nx_end[];
static uint8_t scratch[65536];
static uint32_t expected(uint64_t a,uint64_t n) {return a>=USER_BASE&&a<USER_TOP&&n<=4096&&n<=USER_TOP-a;}
static void wr(uint8_t *p,uint64_t x,unsigned n) {for(unsigned i=0;i<n;i++)p[i]=(uint8_t)(x>>(8*i));}
static void restore(size_t n) {for(size_t i=0;i<n;i++)scratch[i]=elf_hello_start[i];}
int main(void) {
    uint64_t lens[]={0,1,2,4095,4096,4097,0xffffffffull,UINT64_MAX};
    for(uint64_t i=0;i<=8192;i++)for(unsigned j=0;j<8;j++) {
        uint64_t a=USER_BASE-4096+i,b=USER_TOP-4096+i;
        if(rattle_user_range(a,lens[j])!=expected(a,lens[j])||rattle_user_range(b,lens[j])!=expected(b,lens[j]))return 1;
    }
    uint64_t x=0x124821bc154893ull;
    for(unsigned i=0;i<100000;i++) {
        x=x*6364136223846793005ull+1;uint64_t a=x;
        x=x*6364136223846793005ull+1;uint64_t n=x;
        if(rattle_user_range(a,n)!=expected(a,n))return 2;
        a=USER_BASE-4096+(a%0x202000); n&=8191;
        if(rattle_user_range(a,n)!=expected(a,n))return 3;
    }
    struct elf_plan p;
    const uint8_t *starts[]={elf_hello_start,elf_read_start,elf_write_start,elf_io_start,elf_spin_start,elf_nx_start};
    const uint8_t *ends[]={elf_hello_end,elf_read_end,elf_write_end,elf_io_end,elf_spin_end,elf_nx_end};
    for(unsigned i=0;i<6;i++)if(!elf_plan(starts[i],(size_t)(ends[i]-starts[i]),&p))return 4;
    size_t n=(size_t)(elf_hello_end-elf_hello_start);
    if(n>sizeof scratch)return 5;
    uint64_t ph=elf64(elf_hello_start+32);
    restore(n);scratch[0]=0;if(elf_plan(scratch,n,&p))return 6;
    restore(n);wr(scratch+16,3,2);if(elf_plan(scratch,n,&p))return 7;
    restore(n);wr(scratch+32,UINT64_MAX,8);if(elf_plan(scratch,n,&p))return 8;
    restore(n);wr(scratch+ph+32,UINT64_MAX,8);if(elf_plan(scratch,n,&p))return 9;
    restore(n);wr(scratch+ph,3,4);if(elf_plan(scratch,n,&p))return 10;
    restore(n);wr(scratch+ph+4,7,4);if(elf_plan(scratch,n,&p))return 11;
    restore(n);wr(scratch+24,USER_BASE,8);if(elf_plan(scratch,n,&p))return 12;
    restore(n);wr(scratch+ph+56+16,USER_BASE,8);if(elf_plan(scratch,n,&p))return 13;
    restore(n);wr(scratch+ph+16,USER_STACK_LO,8);if(elf_plan(scratch,n,&p))return 14;
    restore(n);wr(scratch+ph+8,UINT64_MAX,8);if(elf_plan(scratch,n,&p))return 15;
    restore(n);wr(scratch+ph+48,3,8);if(elf_plan(scratch,n,&p))return 16;
    if(elf_plan(elf_hello_start,63,&p)||elf_plan(elf_hello_start,65,&p))return 17;
    return 0;
}
RATTLE_SOURCE
    cat > "$src/native-leaf.S" <<'RATTLE_SOURCE'
.text
.balign 16
.global rattle_transition
.type rattle_transition,@function
rattle_transition:
.incbin "transition.bin"
.size rattle_transition,.-rattle_transition
.section .note.GNU-stack,"",@progbits
RATTLE_SOURCE
    cat > "$src/native-pick.S" <<'RATTLE_SOURCE'
.text
.balign 16
.global rattle_pick
.type rattle_pick,@function
rattle_pick:
.incbin "pick.bin"
.size rattle_pick,.-rattle_pick
.section .note.GNU-stack,"",@progbits
RATTLE_SOURCE
    cat > "$src/native-test.c" <<'RATTLE_SOURCE'
#define HOST_TEST
#include "allocator.h"
static uint32_t expected(uint32_t p,uint32_t s,uint32_t o) {
    if (p<FIRST||p>=LAST) return 0;
    if (s==0&&o==1) return 1;
    if (s==1&&o==2) return 2;
    return 0;
}
static void wr32(uint8_t *d,uint32_t x) { for(unsigned i=0;i<4;i++) d[i]=(uint8_t)(x>>(8*i)); }
static void wr64(uint8_t *d,uint64_t x) { wr32(d,(uint32_t)x); wr32(d+4,(uint32_t)(x>>32)); }
static void entry(uint8_t *d,uint64_t base,uint64_t len,uint32_t type) {
    wr32(d,20); wr64(d+4,base); wr64(d+12,len); wr32(d+20,type);
}
int main(void) {
    // Exhaustive bounded combinations plus full-width and selected edge values.
    uint32_t values[]={0,1,2,3,4,511,512,4095,4096,UINT32_MAX};
    for(uint32_t p=0;p<=4097;p++)
        for(unsigned s=0;s<10;s++) for(unsigned o=0;o<10;o++)
            if(rattle_transition(p,values[s],values[o])!=expected(p,values[s],values[o])) return 1;
    uint32_t x=0x29485923u;
    for(unsigned i=0;i<100000;i++) {
        x=x*1664525u+1013904223u; uint32_t p=x;
        x=x*1664525u+1013904223u; uint32_t s=x;
        x=x*1664525u+1013904223u; uint32_t o=x;
        if(rattle_transition(p,s,o)!=expected(p,s,o)) return 2;
        if(rattle_transition(p&8191,s&7,o&7)!=expected(p&8191,s&7,o&7)) return 3;
    }
    uint8_t m[120];
    // Reserved records intentionally precede the usable record.
    entry(m,600ull*4096+1,1,2);
    entry(m+24,1000ull*4096,8192,3);
    entry(m+48,0x100000000ull,4096,1);
    entry(m+72,1100ull*4096+1,0,2);
    entry(m+96,0x200000,0xe00000,1);
    if(!init_map(m,sizeof m) || count_state(FREE)!=LAST-FIRST-3) return 4;
    if(states[600]!=UNAVAILABLE||states[1000]!=UNAVAILABLE||states[1001]!=UNAVAILABLE||states[1100]!=FREE) return 5;
    if(change_page(600,ALLOC)||change_page(1001,ALLOC)||free_page(600)||change_page(511,ALLOC)) return 6;
    if(!allocator_test()) return 7;
    uint32_t p=alloc_page();
    if(p!=512||!allocated(p)||!free_page(p)||free_page(p)) return 8;
    if(init_map(m,sizeof m-1)||count_state(FREE)!=0||alloc_page()!=0) return 9;
    entry(m,UINT64_MAX-15,32,1);
    if(init_map(m,sizeof m)||count_state(FREE)!=0) return 10;
    entry(m,0x200001,8190,1);
    if(!init_map(m,24)||count_state(FREE)!=0) return 11;
    entry(m,0x200001,8191,1);
    if(!init_map(m,24)||count_state(FREE)!=1||alloc_page()!=513||alloc_page()!=0||!free_page(513)) return 12;
    wr32(m,19);
    if(init_map(m,24)||count_state(FREE)!=0) return 13;
    entry(m,0x200000,0xe00000,1);
    if(!init_map(m,24)||count_state(FREE)!=3584||!allocator_test()) return 14;
    return 0;
}
RATTLE_SOURCE
    cat > "$src/scheduler-test.c" <<'RATTLE_SOURCE'
#include "scheduler.h"
#include "serial_ring.h"
static uint8_t stacks[2][STACK_BYTES] __attribute__((aligned(16)));
static struct ring r;
static uint32_t expected(uint32_t cur,uint32_t a,uint32_t b) {
    if(cur>=TASKS) return 0;
    uint32_t allowed[3]={1,a==1,b==1};
    for(uint32_t k=1;k<=3;k++) {
        uint32_t p=(cur+k)%3;
        if(allowed[p]) return p;
    }
    return UINT32_MAX;
}
int main(void) {
    uint32_t vals[]={0,1,2,3,4,511,4096,UINT32_MAX};
    for(uint32_t p=0;p<=4097;p++)
        for(unsigned i=0;i<8;i++) for(unsigned j=0;j<8;j++)
            if(rattle_pick(p,vals[i],vals[j])!=expected(p,vals[i],vals[j])) return 1;
    uint32_t x=0x124381b9u;
    for(unsigned i=0;i<100000;i++) {
        x=x*1664525u+1013904223u; uint32_t c=x;
        x=x*1664525u+1013904223u; uint32_t a=x;
        x=x*1664525u+1013904223u; uint32_t b=x;
        if(rattle_pick(c,a,b)!=expected(c,a,b))return 2;
        if(rattle_pick(c&7,a&3,b&3)!=expected(c&7,a&3,b&3))return 3;
    }
    // Verify each runnable-set cycle visits every runnable task once.
    for(uint32_t a=0;a<=1;a++)for(uint32_t b=0;b<=1;b++) {
        uint32_t cur=0,seen=1;
        for(uint32_t k=0;k<a+b;k++) {
            cur=checked_pick(cur,a,b);
            if(cur>=TASKS || (seen&(1u<<cur))) return 4;
            seen|=1u<<cur;
        }
        if(checked_pick(cur,a,b)!=0 || seen!=(1u|(a<<1)|(b<<2))) return 5;
    }
    if(checked_pick(3,1,1)!=UINT32_MAX || checked_pick(0,2,1)!=UINT32_MAX) return 6;
    for(uint32_t id=1;id<=2;id++) {
        struct irq_frame *f=make_frame(stacks[id-1],id,0x100123);
        if((uintptr_t)f+sizeof *f!=f->rsp || (f->rsp&15)!=8 || f->rdi!=id ||
           f->rip!=0x100123 || f->rflags!=0x202 || f->cs!=8 || f->ss!=0x10 ||
           *(uint64_t *)stacks[id-1]!=GUARD || f->r15 || f->error || f->vector) return 7;
    }
    // Ring wraparound, FIFO order and overflow handling.
    if(rx_pop(&r)!=-1)return 8;
    for(unsigned round=0;round<8;round++) {
        for(unsigned i=0;i<RX_SIZE-1;i++)rx_push(&r,(uint8_t)(i+round));
        rx_push(&r,0x99);
        if(r.dropped!=round+1)return 9;
        for(unsigned i=0;i<RX_SIZE-1;i++)if(rx_pop(&r)!=(uint8_t)(i+round))return 10;
        if(rx_pop(&r)!=-1)return 11;
    }
    return 0;
}
RATTLE_SOURCE
    cat > "$src/native-iret.S" <<'RATTLE_SOURCE'
.text
.global _start
_start:
    leaq frame(%rip),%rdi
    .set n,1
    .rept 15
      movq $n,8*(n-1)(%rdi)
      .set n,n+1
    .endr
    leaq landing(%rip),%rax
    movq %rax,136(%rdi)
    xor %eax,%eax
    movw %cs,%ax
    movq %rax,144(%rdi)
    pushfq
    popq %rax
    movq %rax,152(%rdi)
    leaq alt_top-8(%rip),%rax
    movq %rax,160(%rdi)
    movq $0x4567,(%rax)
    xor %eax,%eax
    movw %ss,%ax
    movq %rax,168(%rdi)
    movq %rdi,%rax
    .include "restore.inc"
landing:
    cmpq $1,%r15
    jne bad
    cmpq $2,%r14
    jne bad
    cmpq $3,%r13
    jne bad
    cmpq $4,%r12
    jne bad
    cmpq $5,%r11
    jne bad
    cmpq $6,%r10
    jne bad
    cmpq $7,%r9
    jne bad
    cmpq $8,%r8
    jne bad
    cmpq $9,%rbp
    jne bad
    cmpq $10,%rdi
    jne bad
    cmpq $11,%rsi
    jne bad
    cmpq $12,%rdx
    jne bad
    cmpq $13,%rcx
    jne bad
    cmpq $14,%rbx
    jne bad
    cmpq $15,%rax
    jne bad
    leaq alt_top-8(%rip),%rax
    cmpq %rax,%rsp
    jne bad
    cmpq $0x4567,(%rsp)
    jne bad
    xor %edi,%edi
    jmp done
bad:
    mov $1,%edi
done:
    mov $60,%eax
    syscall
    ud2
.bss
.balign 16
frame: .skip 176
.balign 16
alt_stack: .skip 16384
alt_top:
.section .note.GNU-stack,"",@progbits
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
    cat > "$src/verify_load.py" <<'RATTLE_SOURCE'
# Compare loaded segments before and after ELF64 -> ELF32 conversion.
import struct,sys
from pathlib import Path

def read(path,bits):
    b=Path(path).read_bytes()
    assert b[:4]==b'\x7fELF' and b[4]==(2 if bits==64 else 1) and b[5]==1
    if bits==64:
        h=struct.unpack_from('<16sHHIQQQIHHHHHH',b)
        fmt='<IIQQQQQQ'
    else:
        h=struct.unpack_from('<16sHHIIIIIHHHHHH',b)
        fmt='<IIIIIIII'
    assert h[1]==2 and h[2]==(62 if bits==64 else 3)
    assert h[9]==struct.calcsize(fmt)
    loads=[]
    for i in range(h[10]):
        v=struct.unpack_from(fmt,b,h[5]+i*h[9])
        if bits==64: typ,flags,off,va,pa,filesz,memsz,align=v
        else: typ,off,va,pa,filesz,memsz,flags,align=v
        if typ!=1: continue
        assert va==pa and 0x100000<=pa and pa+memsz<=0x200000
        assert filesz<=memsz and off+filesz<=len(b)
        loads.append((pa,filesz,memsz,flags,b[off:off+filesz]))
    assert len(loads)==2
    assert any(flags&1 and pa<=h[4]<pa+filesz for pa,filesz,memsz,flags,_ in loads)
    return h[4],loads

assert read(sys.argv[1],64)==read(sys.argv[2],32), "Loaded segments changed during ELF conversion"
print("[PASS] Multiboot ELF32 preserves the exact linked segments and leaves the page pool untouched.")
RATTLE_SOURCE
    cat > "$src/verify_payload.py" <<'RATTLE_SOURCE'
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
for name,file in [('hello','hello.elf'),('read','probe1.elf'),('write','probe2.elf'),('io','probe3.elf'),('spin','probe4.elf'),('nx','probe5.elf')]:
    lo,idx=symbols['elf_'+name+'_start'];hi,j=symbols['elf_'+name+'_end']
    assert idx==j and hi>=lo
    sec=sections[idx]
    assert sec[3]<=lo<=hi<=sec[3]+sec[5]
    actual=b[sec[4]+lo-sec[3]:sec[4]+hi-sec[3]]
    want=(p.parent/file).read_bytes()
    assert actual==want,name
    print('[PASS] Exact bundled',file,hashlib.sha256(want).hexdigest()[:16])
RATTLE_SOURCE

    box() {
        nice -n 10 "$bwrap_bin" --unshare-all --die-with-parent --new-session --clearenv --cap-drop ALL \
            --ro-bind "$tools" /tool --ro-bind "$src" /probe --ro-bind "$repo" /src \
            --bind "$out" /out --proc /proc --dev /dev --tmpfs /tmp --setenv HOME /tmp --chdir /tmp -- "$@"
    }
    logic=()
    while IFS= read -r arg; do logic+=(--logic "$arg"); done < "$out/logic.args"
    rm -f "$out/abi-linux" "$out/abi.theorem" "$out/range.bin" "$out/kernel.elf" "$out/abi-test" "$out/hello.elf"
    python3 "$src/export_allocator.py" extract "$sandbox/output/kernel8/page-linux" "$out/transition.bin"
    python3 "$src/export_scheduler.py" extract "$sandbox/output/kernel9/sched-linux" "$out/pick.bin"
    echo "Checking the universal user-buffer range theorem (2 threads)..."
    time box /tool/rattle theorem --threads 2 --crate-name abicore --output /out/abi.theorem \
        --logic-hashes /out/logic.hashes "${logic[@]}" --antt Lib.antt=/probe/Lib.antt /probe/main.rt
    echo "Compiling verified bounds-checking verdict with fuel=0..."
    time box /tool/rattle verdict --fuel 0 --threads 2 --crate-name abicore --output /out/abi-linux \
        --logic-hashes /out/logic.hashes "${logic[@]}" --table-space 1048576 --stack-size 1048576 /out/abi.theorem
    box /out/abi-linux || fail "Verified user range wrapper failed."
    python3 "$src/export_range.py" extract "$out/abi-linux" "$out/range.bin"
    src="$(cd "$src" && pwd)"; out="$(cd "$out" && pwd)"
    echo "Building standard static Linux ELF executable and five protection probes..."
    (
        cd "$out"
        gcc -O2 -Wall -Wextra -Werror -ffreestanding -fno-builtin -fno-stack-protector -fcf-protection=none \
            -fno-asynchronous-unwind-tables -fno-unwind-tables -m64 -mno-red-zone -mgeneral-regs-only \
            -nostdlib -static -no-pie -Wl,-Ttext-segment=0x40000000,-z,max-page-size=4096,-z,separate-code,-z,noexecstack,--build-id=none \
            "$src/hello.c" "$src/linux-start.S" -o hello.elf
        for i in 1 2 3 4 5; do
            as --64 --defsym PROBE="$i" "$src/probe.S" -o "probe$i.o"
            ld -m elf_x86_64 -static -Ttext-segment=0x40000000 -z max-page-size=4096 -z separate-code -z noexecstack --build-id=none -o "probe$i.elf" "probe$i.o"
        done
        as --64 -I "$src" "$src/native-range.S" -o native-range.o
        as --64 "$src/native-leaf.S" -o native-leaf.o
        as --64 "$src/native-pick.S" -o native-pick.o
        common=(-O2 -Wall -Wextra -Werror -ffreestanding -fno-builtin -fno-tree-loop-distribute-patterns \
                -fcf-protection=none -fno-stack-protector -nostdlib -static -no-pie)
        gcc "${common[@]}" "$src/abi-test.c" "$src/start.S" native-range.o -o abi-test
        gcc "${common[@]}" "$src/native-test.c" "$src/start.S" native-leaf.o -o native-test
        gcc "${common[@]}" "$src/scheduler-test.c" "$src/start.S" native-pick.o -o scheduler-test
        as --64 -I "$src" "$src/native-iret.S" -o native-iret.o
        ld -m elf_x86_64 -static -o native-iret native-iret.o
    )
    echo "Running the exact hello ELF under Linux in the isolated sandbox (expected exit 42)..."
    test_rc=0
    box /out/hello.elf || test_rc=$?
    [[ "$test_rc" == 42 ]] || fail "Linux reference executable returned $test_rc instead of 42."
    echo "[PASS] Linux reference execution."
    test_rc=0
    box /out/abi-test || test_rc=$?
    [[ "$test_rc" == 0 ]] || fail "Range/ELF parser test failed (case $test_rc)."
    echo "[PASS] 331,088 exact range leaf calls and malformed ELF rejection tests."
    box /out/native-test || fail "Allocator regression test failed."
    box /out/scheduler-test || fail "Scheduler regression test failed."
    box /out/native-iret || fail "Native context restore regression test failed."
    echo "[PASS] 1,072,072 allocator/scheduler regression calls and native IRET restore."
    echo "Linking independent kernel with exact Linux ELFs embedded..."
    (
        cd "$out"
        as --64 -I "$src" "$src/boot.S" -o boot.o
        gcc -c -O2 -Wall -Wextra -Werror -ffreestanding -fno-builtin -fno-tree-loop-distribute-patterns \
            -fno-pic -fno-pie -fno-stack-protector -fno-asynchronous-unwind-tables -fno-unwind-tables \
            -fcf-protection=none -m64 -mno-red-zone -mgeneral-regs-only "$src/kernel.c" -o kernel.o
        ld -m elf_x86_64 -T "$src/boot.ld" -o kernel64.elf boot.o kernel.o
        objcopy -O elf32-i386 kernel64.elf kernel.elf
    )
    python3 "$src/export_allocator.py" verify "$out/kernel.elf"
    python3 "$src/export_scheduler.py" verify "$out/kernel.elf"
    python3 "$src/export_range.py" verify "$out/kernel.elf"
    python3 "$src/verify_load.py" "$out/kernel64.elf" "$out/kernel.elf"
    python3 "$src/verify_payload.py" "$out/kernel.elf"
    cp "$out/kernel.elf" "$image.tmp"
    mv "$image.tmp" "$image"
    sha256sum "$image" > "$image.sha256"
    echo "Created $image"
    echo "All previous images and persistent storage untouched."
fi
[[ "$mode" == "--build-only" ]] && exit 0
[[ -r "$image" && -r "$image.sha256" ]] || fail "Build the Linux ABI kernel first."
sha256sum -c "$image.sha256" || fail "Kernel image hash mismatch."
accel="${RATTLEOS_ACCEL:-auto}"
if [[ "$accel" == auto ]]; then
    if [[ -r /dev/kvm && -w /dev/kvm ]]; then accel=kvm; else accel=tcg; fi
fi
case "$accel" in kvm) cpu=host ;; tcg) cpu=max ;; *) fail "RATTLEOS_ACCEL must be auto, kvm, or tcg" ;; esac
echo "Booting RattleOS Linux ABI lab (64 MiB, 1 vCPU, $accel)."
echo "No Linux kernel, initramfs, network or disk. Type help at the guest prompt."
echo "Emergency QEMU exit: Ctrl-a then x."
rc=0
qemu-system-x86_64 -machine q35 -accel "$accel" -cpu "$cpu" -smp 1 -m 64M \
    -kernel "$image" -nic none -no-reboot -nographic \
    -device isa-debug-exit,iobase=0xf4,iosize=0x04 || rc=$?
case "$rc" in
    33) echo "[PASS] ABI lab shut down through the success port." ;;
    37) echo "[PASS] Deliberate kernel exception test halted through the test port." ;;
    35) fail "ABI lab reported a kernel failure or unexpected exception." ;;
    0) echo "QEMU exited without an explicit kernel success code." ;;
    *) echo "QEMU exited with status $rc" >&2; exit "$rc" ;;
esac
