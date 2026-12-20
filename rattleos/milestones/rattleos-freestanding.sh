#!/usr/bin/env bash
# RattleOS milestone 7: restricted freestanding leaf target / Multiboot harness.
# This is NOT a general freestanding backend or a proof about the boot assembly.
# No Linux kernel/initramfs loaded in the VM. No network, disk or physical-device passthrough.
set -euo pipefail
mode="${1:-}"
case "$mode" in ""|--build-only|--boot-only) ;; *) echo "Usage: bash $0 [--build-only|--boot-only]" >&2; exit 2 ;; esac
sandbox="${RATTLE_SANDBOX:-$HOME/src/rattle-sandbox}"
repo="${RATTLE_REPO:-$HOME/src/rattle}"
lab="${RATTLEOS_DIR:-$HOME/src/rattleos-lab}"
src="$sandbox/experiment/freestanding"
out="$sandbox/output/freestanding"
tools="$sandbox/rattle-x86_64-unknown-linux-musl"
image="$lab/rattleos-freestanding.elf"
bwrap_bin="${BWRAP:-bwrap}"
fail() { echo "ERROR: $*" >&2; exit 1; }

if [[ "$mode" != "--build-only" ]]; then
    command -v qemu-system-x86_64 >/dev/null || fail "Missing QEMU."
fi
if [[ "$mode" != "--boot-only" ]]; then
    for cmd in gcc as ld python3 "$bwrap_bin" nice sha256sum; do
        command -v "$cmd" >/dev/null || fail "Missing $cmd."
    done
    [[ -x "$tools/rattle" ]] || fail "Missing Rattle compiler: $tools/rattle"
    [[ -d "$repo/rattle/build/call-table/src" ]] || fail "Missing Rattle call table."
    for f in "$sandbox/output/filesystem/logic.args" "$sandbox/output/filesystem/logic.hashes"; do
        [[ -r "$f" ]] || fail "Missing $f. Complete the previous RattleOS build first."
    done
    mkdir -p "$src" "$out" "$lab"
    cp "$sandbox/output/filesystem/logic.args" "$sandbox/output/filesystem/logic.hashes" "$out/"
    echo "Building restricted freestanding target."
    cat > "$src/main.rt" <<'RATTLE_SOURCE'
// Pure core: page-number reservation, no heap, OS services, or hardware access.
#[inline(never)]
#[total]
pub fn reserve(cursor: u32, limit: u32, pages: u32) -> u32
    ensures exact { (result ≡ 0) ⊎ (result ≡ cursor + pages) }
    ensures safe { (result ≡ 0) ⊎ ((0 < cursor) × (0 < pages) × (cursor < result) × (result ≤ limit) × (limit ≤ 4096)) }
    ensures complete { ((0 < cursor) × (cursor ≤ limit) × (limit ≤ 4096) × (0 < pages) × (cursor + pages ≤ limit)) → result ≡ cursor + pages }
{
    if cursor == 0 { return 0; }
    if limit > 4096 { return 0; }
    if cursor > limit { return 0; }
    if pages == 0 { return 0; }
    if pages > limit - cursor { return 0; }
    cursor + pages
}

fn main() -> u8 {
    if reserve(256, 4096, 32) != 288 { return 1; }
    if reserve(4090, 4096, 7) != 0 { return 2; }
    if reserve(4090, 4096, 6) != 4096 { return 3; }
    if reserve(1, 4097, 1) != 0 { return 4; }
    if reserve(1, 4096, 0) != 0 { return 5; }
    0
}
RATTLE_SOURCE
    cat > "$src/Lib.antt" <<'RATTLE_SOURCE'
from RattleGenerated.Prelude use ThisTarget
mod proofs ⦃this_target : ThisTarget⦄ where
use Rattle.barecore.crate.needs as needs

pub reserve {𝓁} : needs.reserve-needs {𝓁}
reserve = record {
  returns-then-cursor-eq0-clause-exact = λ known. grind_qf;
  returns-then-cursor-eq0-clause-safe = λ known. grind_qf;
  returns-then-cursor-eq0-clause-complete = λ known. λ allowed. grind_qf;
  returns-then-limit-gt4096-clause-exact = λ known. grind_qf;
  returns-then-limit-gt4096-clause-safe = λ known. grind_qf;
  returns-then-limit-gt4096-clause-complete = λ known. λ allowed. grind_qf;
  returns-then-cursor-limit-clause-exact = λ known. grind_qf;
  returns-then-cursor-limit-clause-safe = λ known. grind_qf;
  returns-then-cursor-limit-clause-complete = λ known. λ allowed. grind_qf;
  returns-then-pages-eq0-clause-exact = λ known. grind_qf;
  returns-then-pages-eq0-clause-safe = λ known. grind_qf;
  returns-then-pages-eq0-clause-complete = λ known. λ allowed. grind_qf;
  overflow_sub-limit = λ known. grind_qf;
  returns-then-pages-limit-clause-exact = λ known. grind_qf;
  returns-then-pages-limit-clause-safe = λ known. grind_qf;
  returns-then-pages-limit-clause-complete = λ known. λ allowed. grind_qf;
  overflow_add-result = λ known. grind_qf;
  returns-clause-exact = λ known. grind_qf;
  returns-clause-safe = λ known. grind_qf;
  returns-clause-complete = λ known. λ allowed. grind_qf;
}
RATTLE_SOURCE
    cat > "$src/export_leaf.py" <<'RATTLE_SOURCE'
# Deliberately narrow freestanding linker bridge: accept only the audited
# register-only leaf emitted by this pinned Rattle version (fuel=0 verdict).
import hashlib, struct, sys
from pathlib import Path

APPROVED = bytes.fromhex("8bcf448bc6448bca85ff750333c0c381fe00100000760333c0c3413bc8760333c0c385d2750333c0c3442bc1453bc8760333c0c34103c9488bc1c3")
APPROVED_SHA = "cf058b13dd944979e947610d626a5e13df06ae438f5cdeb767f7f330de766196"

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
    code=symbol(sys.argv[2],'barecore::reserve',62,64)
    approved(code)
    Path(sys.argv[3]).write_bytes(code)
    print(f"[PASS] Extracted the exact audited {len(code)}-byte leaf from the verified Linux verdict.")
    print("Leaf SHA-256:",APPROVED_SHA)
elif sys.argv[1]=='verify':
    approved(symbol(sys.argv[2],'rattle_reserve',3,32))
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
    cat > "$src/boot.S" <<'RATTLE_SOURCE'
/* Trusted, minimal Multiboot 1 harness. No Linux runtime, disk, or network.
   The Rattle reserve leaf is included byte-for-byte in .text.rattle. */
.set MB_MAGIC, 0x1badb002
.set MB_FLAGS, 0x00000003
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
    movl $stack_top,%esp
    /* QEMU Multiboot starts in 32-bit protected mode, paging off. */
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
    /* Identity-map only the first 64 MiB using 2 MiB pages. */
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
    call uart_init
    movl $banner,%esi
    call print
    /* Check EFER.LMA directly. */
    movl $0xc0000080,%ecx
    rdmsr
    testl $0x400,%eax
    jz failed
    movl $long_ok,%esi
    call print

    /* Same exact Rattle leaf, now with arguments set by the bare-metal harness. */
    movl $512,%edi
    movl $4096,%esi
    movl $32,%edx
    call rattle_reserve
    cmpl $544,%eax
    jne failed
    movl $valid_ok,%esi
    call print

    movl $4090,%edi
    movl $4096,%esi
    movl $6,%edx
    call rattle_reserve
    cmpl $4096,%eax
    jne failed
    movl $boundary_ok,%esi
    call print

    movl $4090,%edi
    movl $4096,%esi
    movl $7,%edx
    call rattle_reserve
    testl %eax,%eax
    jnz failed
    movl $overflow_ok,%esi
    call print

    movl $512,%edi
    movl $4096,%esi
    movl $0xffffffff,%edx
    call rattle_reserve
    testl %eax,%eax
    jnz failed
    movl $huge_ok,%esi
    call print

    movl $0,%edi
    movl $4096,%esi
    movl $1,%edx
    call rattle_reserve
    testl %eax,%eax
    jnz failed
    movl $512,%edi
    movl $4097,%esi
    movl $1,%edx
    call rattle_reserve
    testl %eax,%eax
    jnz failed
    movl $512,%edi
    movl $4096,%esi
    movl $0,%edx
    call rattle_reserve
    testl %eax,%eax
    jnz failed
    movl $invalid_ok,%esi
    call print

    /* Actual RAM access is trusted assembly. The page range is reserved by the leaf. */
    movl $512,%edi
    movl $4096,%esi
    movl $1,%edx
    call rattle_reserve
    cmpl $513,%eax
    jne failed
    movl $0x200000,%edi
    movl $0x52415454,(%rdi)
    cmpl $0x52415454,(%rdi)
    jne failed
    movl $0, (%rdi)
    movl $513,cursor(%rip)
    movl $ram_ok,%esi
    call print
    movl $tests_ok,%esi
    call print

    /* Tiny interactive harness; not a full OS shell. */
    movl $menu,%esi
    call print
prompt:
    movl $prompt_text,%esi
    call print
read_key:
    call uart_get
    cmpb $13,%al
    je read_key
    cmpb $10,%al
    je read_key
    cmpb $'q',%al
    je passed
    cmpb $'1',%al
    je one
    cmpb $'2',%al
    je thirtytwo
    cmpb $'3',%al
    je too_many
    movl $menu,%esi
    call print
    jmp prompt
one:
    movl $1,%edx
    jmp request
thirtytwo:
    movl $32,%edx
    jmp request
too_many:
    movl $4096,%edx
request:
    movl cursor(%rip),%edi
    movl $4096,%esi
    call rattle_reserve
    testl %eax,%eax
    jz deny
    movl %eax,cursor(%rip)
    movl $admit,%esi
    call print
    movl cursor(%rip),%eax
    call hex32
    movl $newline,%esi
    call print
    jmp prompt
deny:
    movl $deny_text,%esi
    call print
    jmp prompt

passed:
    movl $bye,%esi
    call print
    movw $0xf4,%dx
    movl $0x10,%eax
    outl %eax,%dx
    jmp halt
failed:
    movl $error_text,%esi
    call print
    movw $0xf4,%dx
    movl $0x11,%eax
    outl %eax,%dx
halt:
    cli
3:  hlt
    jmp 3b

uart_init:
    movw $0x3f9,%dx
    xorl %eax,%eax
    outb %al,%dx
    movw $0x3fb,%dx
    movb $0x80,%al
    outb %al,%dx
    movw $0x3f8,%dx
    movb $1,%al
    outb %al,%dx
    movw $0x3f9,%dx
    xorl %eax,%eax
    outb %al,%dx
    movw $0x3fb,%dx
    movb $3,%al
    outb %al,%dx
    movw $0x3fa,%dx
    movb $0xc7,%al
    outb %al,%dx
    movw $0x3fc,%dx
    movb $3,%al
    outb %al,%dx
    ret
uart_put:
    movb %al,%r8b
4:  movw $0x3fd,%dx
    inb %dx,%al
    testb $0x20,%al
    jnz 5f
    pause
    jmp 4b
5:  movw $0x3f8,%dx
    movb %r8b,%al
    outb %al,%dx
    ret
uart_get:
6:  movw $0x3fd,%dx
    inb %dx,%al
    testb $1,%al
    jnz 7f
    pause
    jmp 6b
7:  movw $0x3f8,%dx
    inb %dx,%al
    ret
print:
    subq $8,%rsp
8:  lodsb
    testb %al,%al
    jz 9f
    call uart_put
    jmp 8b
9:  addq $8,%rsp
    ret
hex32:
    subq $8,%rsp
    movl %eax,%r9d
    movl $8,%r10d
10: movl %r9d,%eax
    shrl $28,%eax
    cmpb $10,%al
    jb 11f
    addb $('a'-10),%al
    jmp 12f
11: addb $'0',%al
12: call uart_put
    shll $4,%r9d
    decl %r10d
    jnz 10b
    addq $8,%rsp
    ret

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
banner: .asciz "\r\n====================================\r\n RattleOS - freestanding target lab\r\n No Linux kernel or system calls\r\n====================================\r\n"
long_ok: .asciz "[PASS] CPU in 64-bit long mode\r\n"
valid_ok: .asciz "[PASS] Rattle machine code: 32-page reservation\r\n"
boundary_ok: .asciz "[PASS] Exact upper-bound reservation\r\n"
overflow_ok: .asciz "[PASS] Out-of-bounds request denied\r\n"
huge_ok: .asciz "[PASS] Integer-overflow request denied\r\n"
invalid_ok: .asciz "[PASS] Invalid cursor/limit/zero size denied\r\n"
ram_ok: .asciz "[PASS] Reserved page in VM RAM written and read back\r\n"
tests_ok: .asciz "[PASS] Freestanding leaf executed without Linux\r\n"
menu: .asciz "\r\n1 = reserve 1 page | 2 = reserve 32 pages | 3 = oversize request | q = exit\r\n"
prompt_text: .asciz "bare> "
admit: .asciz "[ADMIT] next page index = 0x"
deny_text: .asciz "[DENY] request exceeds remaining pool or is invalid\r\n"
newline: .asciz "\r\n"
error_text: .asciz "[FAIL] freestanding test\r\n"
bye: .asciz "Freestanding harness passed. Exiting QEMU.\r\n"

.section .data,"aw",@progbits
.balign 4
cursor: .long 512

.section .bss,"aw",@nobits
.balign 4096
page_tables:
pml4: .skip 4096
pdpt: .skip 4096
pd: .skip 4096
.balign 16
stack_bottom: .skip 16384
stack_top:

.section .text.rattle,"ax",@progbits
.balign 16
.global rattle_reserve
.type rattle_reserve,@function
rattle_reserve:
.incbin "reserve.bin"
.size rattle_reserve,.-rattle_reserve
.section .note.GNU-stack,"",@progbits
RATTLE_SOURCE
    cat > "$src/boot.ld" <<'RATTLE_SOURCE'
OUTPUT_FORMAT(elf32-i386)
OUTPUT_ARCH(i386)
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
    cat > "$src/native-leaf.S" <<'RATTLE_SOURCE'
.text
.balign 16
.global rattle_reserve
.type rattle_reserve,@function
rattle_reserve:
.incbin "reserve.bin"
.size rattle_reserve,.-rattle_reserve
.section .note.GNU-stack,"",@progbits
RATTLE_SOURCE
    cat > "$src/native-test.c" <<'RATTLE_SOURCE'
/* Executed inside the same offline sandbox as the verified Linux wrapper.
   Test the same bytes and System V register ABI used by the boot harness. */
typedef unsigned int u32;
extern u32 rattle_reserve(u32 cursor,u32 limit,u32 pages);
static u32 expected(u32 c,u32 l,u32 n) {
    unsigned long end=(unsigned long)c+n;
    return c&&n&&l<=4096&&end<=l?(u32)end:0;
}
static int test(u32 c,u32 l,u32 n) {
    return rattle_reserve(c,l,n)==expected(c,l,n);
}
int main(void) {
    // Every pair of cursor and limit in [0,4097], at six edge-case request sizes.
    for(u32 c=0;c<=4097;c++)for(u32 l=0;l<=4097;l++){
        u32 remaining=c<=l?l-c:0;
        if(!test(c,l,0)||!test(c,l,1)||!test(c,l,32)||
           !test(c,l,remaining)||!test(c,l,remaining+1)||!test(c,l,0xffffffffu))return 1;
    }
    // Deterministic full-width and small-domain test cases.
    u32 x=0x12345678;
    for(u32 i=0;i<100000;i++){
        x=x*1664525u+1013904223u;u32 c=x;
        x=x*1664525u+1013904223u;u32 l=x;
        x=x*1664525u+1013904223u;u32 n=x;
        if(!test(c,l,n)||!test(c&8191,l&8191,n&8191))return 2;
    }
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

    box() {
        nice -n 10 "$bwrap_bin" --unshare-all --die-with-parent --new-session --clearenv --cap-drop ALL \
            --ro-bind "$tools" /tool --ro-bind "$src" /probe --ro-bind "$repo" /src \
            --bind "$out" /out --proc /proc --dev /dev --tmpfs /tmp --setenv HOME /tmp --chdir /tmp -- "$@"
    }
    logic=()
    while IFS= read -r arg; do logic+=(--logic "$arg"); done < "$out/logic.args"
    rm -f "$out/core-linux" "$out/core.theorem" "$out/reserve.bin" "$out/bare-test.elf" "$out/native-test"
    echo "Checking the universal page-reservation theorem (2 threads)..."
    time box /tool/rattle theorem --threads 2 --crate-name barecore --output /out/core.theorem \
        --logic-hashes /out/logic.hashes "${logic[@]}" --antt Lib.antt=/probe/Lib.antt /probe/main.rt
    echo "Compiling a verified verdict with specialization/inlining fuel set to zero..."
    time box /tool/rattle verdict --fuel 0 --threads 2 --crate-name barecore --output /out/core-linux \
        --logic-hashes /out/logic.hashes "${logic[@]}" --table-space 1048576 --stack-size 1048576 /out/core.theorem
    box /out/core-linux || fail "Verified Linux wrapper failed."
    echo "[PASS] Verified Linux wrapper tests."
    python3 "$src/export_leaf.py" extract "$out/core-linux" "$out/reserve.bin"
    src="$(cd "$src" && pwd)"; out="$(cd "$out" && pwd)"
    echo "Testing the identical leaf using a native freestanding ABI wrapper..."
    (
        cd "$out"
        as --64 "$src/native-leaf.S" -o native-leaf.o
        gcc -O2 -Wall -Wextra -Werror -ffreestanding -fno-stack-protector -nostdlib -static -no-pie \
            "$src/native-test.c" "$src/start.S" native-leaf.o -o native-test
    )
    time box /out/native-test || fail "Native ABI tests failed."
    echo "[PASS] 100,961,624 direct calls to the extracted leaf."
    echo "Assembling the independent Multiboot harness..."
    (
        cd "$out"
        as --32 "$src/boot.S" -o boot.o
        ld -m elf_i386 -T "$src/boot.ld" -o bare-test.elf boot.o
    )
    python3 "$src/export_leaf.py" verify "$out/bare-test.elf"
    cp "$out/bare-test.elf" "$image.tmp"
    mv "$image.tmp" "$image"
    sha256sum "$image" > "$image.sha256"
    echo "Created $image"
    echo "Previous Linux-based images and persistent RattleFS disk untouched."
fi
[[ "$mode" == "--build-only" ]] && exit 0
[[ -r "$image" && -r "$image.sha256" ]] || fail "Build the freestanding harness first."
sha256sum -c "$image.sha256" || fail "Boot image hash mismatch."
accel="${RATTLEOS_ACCEL:-auto}"
if [[ "$accel" == auto ]]; then
    if [[ -r /dev/kvm && -w /dev/kvm ]]; then accel=kvm; else accel=tcg; fi
fi
case "$accel" in kvm) cpu=host ;; tcg) cpu=max ;; *) fail "RATTLEOS_ACCEL must be auto, kvm, or tcg" ;; esac
echo "Booting independent freestanding harness (64 MiB, 1 vCPU, $accel)."
echo "No Linux kernel, initramfs, network or disk. Press q inside the harness to exit."
echo "Emergency QEMU exit: Ctrl-a then x."
rc=0
qemu-system-x86_64 -machine q35 -accel "$accel" -cpu "$cpu" -smp 1 -m 64M \
    -kernel "$image" -nic none -no-reboot -nographic \
    -device isa-debug-exit,iobase=0xf4,iosize=0x04 || rc=$?
case "$rc" in
    33) echo "[PASS] Bare-metal harness exited through the success port." ;;
    35) fail "Bare-metal harness reported a failure." ;;
    0) echo "QEMU exited without an explicit harness success code." ;;
    *) echo "QEMU exited with status $rc" >&2; exit "$rc" ;;
esac
