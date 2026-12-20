#!/usr/bin/env bash
# RattleOS milestone 8: independent x86-64 kernel prototype.
# Verified leaf governs page-state transition decisions; C/assembly/boot glue is trusted.
# No Linux in the guest. No host disks, network, passthrough, or root privileges.
set -euo pipefail
mode="${1:-}"
case "$mode" in ""|--build-only|--boot-only) ;; *) echo "Usage: bash $0 [--build-only|--boot-only]" >&2; exit 2 ;; esac
sandbox="${RATTLE_SANDBOX:-$HOME/src/rattle-sandbox}"
repo="${RATTLE_REPO:-$HOME/src/rattle}"
lab="${RATTLEOS_DIR:-$HOME/src/rattleos-lab}"
src="$sandbox/experiment/kernel8"
out="$sandbox/output/kernel8"
tools="$sandbox/rattle-x86_64-unknown-linux-musl"
image="$lab/rattleos-kernel.elf"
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
    printf '%s  %s\n' "$compiler_sha" "$tools/rattle" | sha256sum -c - || fail "Compiler differs from the audited milestone 7 build."
    for name in logic.args logic.hashes; do
        [[ -r "$sandbox/output/freestanding/$name" ]] || fail "Missing milestone 7 output: $name"
    done
    mkdir -p "$src" "$out" "$lab"
    cp "$sandbox/output/freestanding/logic.args" "$sandbox/output/freestanding/logic.hashes" "$out/"
    echo "Building RattleOS 0.0.5 independent kernel."
    cat > "$src/main.rt" <<'RATTLE_SOURCE'
// State 0: free, 1: allocated, other: unavailable.
// Operation 1: allocate, 2: release. Return 0: deny, 1: mark allocated, 2: mark free.
#[inline(never)]
#[total]
pub fn transition(page: u32, state: u32, op: u32) -> u32
    ensures result_range { result ≤ 2 }
    ensures alloc_safe { (result ≡ 1) → (512 ≤ page) × (page < 4096) × (state ≡ 0) × (op ≡ 1) }
    ensures free_safe { (result ≡ 2) → (512 ≤ page) × (page < 4096) × (state ≡ 1) × (op ≡ 2) }
    ensures complete_alloc { ((512 ≤ page) × (page < 4096) × (state ≡ 0) × (op ≡ 1)) → result ≡ 1 }
    ensures complete_free { ((512 ≤ page) × (page < 4096) × (state ≡ 1) × (op ≡ 2)) → result ≡ 2 }
{
    if page < 512 { return 0; }
    if page >= 4096 { return 0; }
    if state == 0 {
        if op == 1 { return 1; }
    }
    if state == 1 {
        if op == 2 { return 2; }
    }
    0
}
fn main() -> u8 {
    if transition(512, 0, 1) != 1 { return 1; }
    if transition(512, 1, 2) != 2 { return 2; }
    if transition(512, 0, 2) != 0 { return 3; }
    if transition(512, 1, 1) != 0 { return 4; }
    if transition(511, 0, 1) != 0 { return 5; }
    if transition(4096, 1, 2) != 0 { return 6; }
    0
}
RATTLE_SOURCE
    cat > "$src/Lib.antt" <<'RATTLE_SOURCE'
from RattleGenerated.Prelude use ThisTarget
mod proofs ⦃this_target : ThisTarget⦄ where
use Rattle.pagecore.crate.needs as needs

pub transition {𝓁} : needs.transition-needs {𝓁}
transition = record {
  returns-then-page-lt512-clause-result_range = λ known. grind_qf;
  returns-then-page-lt512-clause-alloc_safe = λ known. λ allowed. grind_qf;
  returns-then-page-lt512-clause-free_safe = λ known. λ allowed. grind_qf;
  returns-then-page-lt512-clause-complete_alloc = λ known. λ allowed. grind_qf;
  returns-then-page-lt512-clause-complete_free = λ known. λ allowed. grind_qf;
  returns-then-page-ge4096-clause-result_range = λ known. grind_qf;
  returns-then-page-ge4096-clause-alloc_safe = λ known. λ allowed. grind_qf;
  returns-then-page-ge4096-clause-free_safe = λ known. λ allowed. grind_qf;
  returns-then-page-ge4096-clause-complete_alloc = λ known. λ allowed. grind_qf;
  returns-then-page-ge4096-clause-complete_free = λ known. λ allowed. grind_qf;
  returns-then-op-eq1-clause-result_range = λ known. grind_qf;
  returns-then-op-eq1-clause-alloc_safe = λ known. λ allowed. grind_qf;
  returns-then-op-eq1-clause-free_safe = λ known. λ allowed. grind_qf;
  returns-then-op-eq1-clause-complete_alloc = λ known. λ allowed. grind_qf;
  returns-then-op-eq1-clause-complete_free = λ known. λ allowed. grind_qf;
  returns-then-op-eq2-clause-result_range = λ known. grind_qf;
  returns-then-op-eq2-clause-alloc_safe = λ known. λ allowed. grind_qf;
  returns-then-op-eq2-clause-free_safe = λ known. λ allowed. grind_qf;
  returns-then-op-eq2-clause-complete_alloc = λ known. λ allowed. grind_qf;
  returns-then-op-eq2-clause-complete_free = λ known. λ allowed. grind_qf;
  returns-clause-result_range = λ known. grind_qf;
  returns-clause-alloc_safe = λ known. λ allowed. grind_qf;
  returns-clause-free_safe = λ known. λ allowed. grind_qf;
  returns-clause-complete_alloc = λ known. λ allowed. grind_qf;
  returns-clause-complete_free = λ known. λ allowed. grind_qf;
}
RATTLE_SOURCE
    cat > "$src/export_leaf.py" <<'RATTLE_SOURCE'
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
    movq %rsp,%r12
    movq 120(%r12),%rdi
    movq 128(%r12),%rsi
    movq 136(%r12),%rdx
    andq $-16,%rsp
    call exception_dispatch
    movq %r12,%rsp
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
.section .rodata,"a",@progbits
.balign 8
gdt:
    .quad 0
    .quad 0x00af9a000000ffff
    .quad 0x00cf92000000ffff
gdt_end:
gdt_ptr:
    .word gdt_end-gdt-1
    .long gdt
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
    .quad isr255
.section .data,"aw",@progbits
.balign 4
mb_info: .long 0
.section .bss,"aw",@nobits
.balign 4096
page_tables:
pml4: .skip 4096
pdpt: .skip 4096
pd: .skip 4096
.balign 16
stack_bottom: .skip 32768
stack_top:
.section .text.rattle,"ax",@progbits
.balign 16
.global rattle_transition
.type rattle_transition,@function
rattle_transition:
.incbin "transition.bin"
.size rattle_transition,.-rattle_transition
.section .note.GNU-stack,"",@progbits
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
static inline void out8(uint16_t port,uint8_t v) { __asm__ volatile("outb %0,%1"::"a"(v),"Nd"(port)); }
static inline uint8_t in8(uint16_t port) { uint8_t v; __asm__ volatile("inb %1,%0":"=a"(v):"Nd"(port)); return v; }
static void uart_init(void) {
    out8(0x3f9,0); out8(0x3fb,0x80); out8(0x3f8,1); out8(0x3f9,0);
    out8(0x3fb,3); out8(0x3fa,0xc7); out8(0x3fc,3);
}
static void put_raw(char c) {
    while (!(in8(0x3fd)&0x20)) __asm__ volatile("pause");
    out8(0x3f8,(uint8_t)c);
}
static void put(char c) { if (c=='\n') put_raw('\r'); put_raw(c); }
static void print(const char *s) { while (*s) put(*s++); }
static char getch(void) {
    while (!(in8(0x3fd)&1)) __asm__ volatile("pause");
    return (char)in8(0x3f8);
}
static void hex(uint64_t n) {
    const char *digits="0123456789abcdef";
    print("0x");
    for (int i=60;i>=0;i-=4) put(digits[(n>>i)&15]);
}
static void dec(uint32_t n) {
    char buf[10]; unsigned i=0;
    do { buf[i++]=(char)('0'+n%10); n/=10; } while(n);
    while(i) put(buf[--i]);
}
__attribute__((noreturn)) static void stop(uint32_t code) {
    __asm__ volatile("outl %0,%1"::"a"(code),"Nd"((uint16_t)0xf4));
    for (;;) __asm__ volatile("cli; hlt");
}
__attribute__((noreturn)) static void fail(const char *s) {
    print("[FAIL] "); print(s); put('\n'); stop(0x11);
}
struct __attribute__((packed)) idt_entry { uint16_t lo,selector; uint8_t ist,attr; uint16_t mid; uint32_t hi,zero; };
struct __attribute__((packed)) idtr { uint16_t limit; uint64_t base; };
static struct idt_entry idt[256] __attribute__((aligned(16)));
extern const uintptr_t exception_stubs[33];
static volatile uint32_t traps, expect_fault;
void exception_dispatch(uint64_t vector,uint64_t error,uint64_t rip) {
    if (vector==3) { traps++; return; }
    print("\n[KERNEL PANIC] CPU exception "); dec((uint32_t)vector);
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
        uintptr_t p=exception_stubs[i<32?i:32];
        idt[i]=(struct idt_entry){(uint16_t)p,8,0,0x8e,(uint16_t)(p>>16),(uint32_t)(p>>32),0};
    }
    struct idtr ptr={sizeof(idt)-1,(uintptr_t)idt};
    __asm__ volatile("lidt %0"::"m"(ptr):"memory");
    // No external IRQ delivery or scheduling yet.
    out8(0x21,0xff); out8(0xa1,0xff);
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
    } else if (n==1 && eq(a[0],"trap")) {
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
        char c=getch();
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
          " RattleOS 0.0.5 - Independent kernel\n"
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
    print("Type help for commands.\n");
    shell();
    fail("Shell returned");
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

    box() {
        nice -n 10 "$bwrap_bin" --unshare-all --die-with-parent --new-session --clearenv --cap-drop ALL \
            --ro-bind "$tools" /tool --ro-bind "$src" /probe --ro-bind "$repo" /src \
            --bind "$out" /out --proc /proc --dev /dev --tmpfs /tmp --setenv HOME /tmp --chdir /tmp -- "$@"
    }
    logic=()
    while IFS= read -r arg; do logic+=(--logic "$arg"); done < "$out/logic.args"
    rm -f "$out/page-linux" "$out/page.theorem" "$out/transition.bin" "$out/kernel.elf" "$out/native-test"
    echo "Checking the page-state transition theorem (2 threads)..."
    time box /tool/rattle theorem --threads 2 --crate-name pagecore --output /out/page.theorem \
        --logic-hashes /out/logic.hashes "${logic[@]}" --antt Lib.antt=/probe/Lib.antt /probe/main.rt
    echo "Compiling verified verdict (fuel=0 preserves the leaf)..."
    time box /tool/rattle verdict --fuel 0 --threads 2 --crate-name pagecore --output /out/page-linux \
        --logic-hashes /out/logic.hashes "${logic[@]}" --table-space 1048576 --stack-size 1048576 /out/page.theorem
    box /out/page-linux || fail "Verified Linux wrapper tests failed."
    echo "[PASS] Verified wrapper tests."
    python3 "$src/export_leaf.py" extract "$out/page-linux" "$out/transition.bin"
    src="$(cd "$src" && pwd)"; out="$(cd "$out" && pwd)"
    echo "Testing exact machine code and physical allocator with synthetic RAM maps..."
    (
        cd "$out"
        as --64 "$src/native-leaf.S" -o native-leaf.o
        gcc -O2 -Wall -Wextra -Werror -ffreestanding -fno-builtin -fno-tree-loop-distribute-patterns \
            -fno-stack-protector -nostdlib -static -no-pie "$src/native-test.c" "$src/start.S" native-leaf.o -o native-test
    )
    test_rc=0
    box /out/native-test || test_rc=$?
    [[ "$test_rc" == 0 ]] || fail "Native allocator/ABI tests failed (case $test_rc)."
    echo "[PASS] 609,800 direct leaf tests; simulated reserved holes, malformed maps, frame reuse, scrubbing and exhaustion."
    echo "Linking freestanding kernel..."
    (
        cd "$out"
        as --64 "$src/boot.S" -o boot.o
        gcc -c -O2 -Wall -Wextra -Werror -ffreestanding -fno-builtin -fno-tree-loop-distribute-patterns \
            -fno-pic -fno-pie -fno-stack-protector -fno-asynchronous-unwind-tables -fno-unwind-tables \
            -fcf-protection=none -m64 -mno-red-zone -mgeneral-regs-only "$src/kernel.c" -o kernel.o
        ld -m elf_x86_64 -T "$src/boot.ld" -o kernel64.elf boot.o kernel.o
        # Relocations are already resolved; wrap the exact loaded bytes as Multiboot ELF32
        # so QEMU uses the same 32-bit boot path as milestone 7.
        objcopy -O elf32-i386 kernel64.elf kernel.elf
    )
    python3 "$src/export_leaf.py" verify "$out/kernel.elf"
    python3 "$src/verify_load.py" "$out/kernel64.elf" "$out/kernel.elf"
    cp "$out/kernel.elf" "$image.tmp"
    mv "$image.tmp" "$image"
    sha256sum "$image" > "$image.sha256"
    echo "Created $image"
    echo "Milestone 7 image and all Linux-backed images / persistent disk untouched."
fi
[[ "$mode" == "--build-only" ]] && exit 0
[[ -r "$image" && -r "$image.sha256" ]] || fail "Build the independent kernel first."
sha256sum -c "$image.sha256" || fail "Kernel image hash mismatch."
accel="${RATTLEOS_ACCEL:-auto}"
if [[ "$accel" == auto ]]; then
    if [[ -r /dev/kvm && -w /dev/kvm ]]; then accel=kvm; else accel=tcg; fi
fi
case "$accel" in kvm) cpu=host ;; tcg) cpu=max ;; *) fail "RATTLEOS_ACCEL must be auto, kvm, or tcg" ;; esac
echo "Booting RattleOS independent kernel (64 MiB, 1 vCPU, $accel)."
echo "No Linux kernel, initramfs, network or disk. Type help at the guest prompt."
echo "Emergency QEMU exit: Ctrl-a then x."
rc=0
qemu-system-x86_64 -machine q35 -accel "$accel" -cpu "$cpu" -smp 1 -m 64M \
    -kernel "$image" -nic none -no-reboot -nographic \
    -device isa-debug-exit,iobase=0xf4,iosize=0x04 || rc=$?
case "$rc" in
    33) echo "[PASS] Independent kernel shut down through the success port." ;;
    37) echo "[PASS] Deliberate CPU exception test halted through the test port." ;;
    35) fail "Independent kernel reported a failure or unexpected exception." ;;
    0) echo "QEMU exited without an explicit kernel success code." ;;
    *) echo "QEMU exited with status $rc" >&2; exit "$rc" ;;
esac
