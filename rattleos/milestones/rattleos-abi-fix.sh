#!/usr/bin/env bash
# RattleOS 0.0.7a: fix user exception -> shell segment restoration.
# Reuses the previous formally checked leaves and exact Linux ELFs; no proof rebuild.
# Original kernel image, other milestones and persistent disk are not modified.
set -euo pipefail
mode="${1:-}"
case "$mode" in ""|--build-only|--boot-only) ;; *) echo "Usage: bash $0 [--build-only|--boot-only]" >&2; exit 2 ;; esac
sandbox="${RATTLE_SANDBOX:-$HOME/src/rattle-sandbox}"
lab="${RATTLEOS_DIR:-$HOME/src/rattleos-lab}"
oldsrc="$sandbox/experiment/kernel10"
oldout="$sandbox/output/kernel10"
src="$sandbox/experiment/kernel10-fix"
out="$sandbox/output/kernel10-fix"
image="$lab/rattleos-abi-fixed.elf"
fail() { echo "ERROR: $*" >&2; exit 1; }
if [[ "$mode" != --build-only ]]; then
    command -v qemu-system-x86_64 >/dev/null || fail "Missing QEMU."
fi
if [[ "$mode" != --boot-only ]]; then
    for cmd in gcc as ld objcopy python3 sha256sum; do
        command -v "$cmd" >/dev/null || fail "Missing $cmd."
    done
    [[ -d "$oldsrc" && -d "$oldout" ]] || fail "Run the original milestone 10A build first."
    mkdir -p "$src" "$out" "$lab"
    echo "Re-linking ABI kernel with corrected CPL3 exit restoration..."
    (
        cd "$oldsrc"
        sha256sum -c - <<'EXPECTED_SOURCES'
36e46f32434f901c6bbe8417bee55a118507fa96eeed415788077d0f35730392  allocator.h
8e0e1d53aa4b0a43d6883e153d597200b197e584ed50648b72b3fcf52c5468eb  scheduler.h
c64748f04000838c8bfbed5d395ff4cce1fdf6781f3c0ce84c6c09212c4d2200  serial_ring.h
691b6a5c6f2c0704abcdad36f87ff6d34330ea350ba85f8681d2553e7c324c1e  elf_loader.h
29d65725740a655158972c3bd0ea708c5b15bafeebcc221d36a4f23260a54c75  boot.ld
37e549c9cd95387f3459ed308cd22b1d66a5903f32b7ec9e9c103f3c8460d3ea  payloads.inc
0e52044b03df8ffb22d7188e6d10a8cb13617d464e4c100c725fbd3612665dfa  restore.inc
dbac5411365833ab1b2b5710a0ae636857c92850c0e86375508a3d91eb7a9bcb  export_allocator.py
a659bb1e6e10830c0e174837e0cc8aa419211f8f64916e9e61da2b2ee5c05981  export_scheduler.py
588753646d6e42f886ca4e9b7145a33643cb57c5a6d7e1d47433f7fb774c69ca  export_range.py
42ecc52f5b0b543cb8c9cfcd4efb402dfba29c152927cfd2008926854fb04cb7  verify_load.py
2e86b62630a8abc9cf6dc30794680263dfef45629971a6d2391409ec6e67d86a  verify_payload.py
EXPECTED_SOURCES
    ) || fail "Original source files have changed."
    for name in allocator.h scheduler.h serial_ring.h elf_loader.h boot.ld payloads.inc restore.inc export_allocator.py export_scheduler.py export_range.py verify_load.py verify_payload.py; do cp "$oldsrc/$name" "$src/$name"; done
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
          " RattleOS 0.0.7a - Linux ABI lab\n"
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
static void wait_ticks(uint64_t n);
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
        uint16_t ss,cs; uint64_t flags,cr3;
        __asm__ volatile("mov %%ss,%0; mov %%cs,%1; pushfq; popq %2; mov %%cr3,%3"
            :"=r"(ss),"=r"(cs),"=r"(flags),"=r"(cr3)::"memory");
        if(ss!=0x10 || cs!=8 || (flags&0x200) || cr3!=kernel_cr3)
            fail("User exit did not restore kernel SS/CS/IF/CR3");
        print("[RETURN] SS on entry=");hex(user_exit_ss);print(" restored=");hex(ss);put('\n');
    }
    user_release();
    if(count_state(USED)!=before) fail("ELF page accounting");
    ready[1]=old1;ready[2]=old2;
    irq_on();
    // Verify at least two timer IRQs through the ordinary shell scheduler
    // after every user exit/fault, instead of leaving the race timing-dependent.
    wait_ticks(2);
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

    # Re-extract the exact approved leaves from the previously checked verdicts.
    for f in "$sandbox/output/kernel8/page-linux" "$sandbox/output/kernel9/sched-linux" "$oldout/abi-linux"; do
        [[ -r "$f" ]] || fail "Missing previous verified verdict: $f"
    done
    python3 "$src/export_allocator.py" extract "$sandbox/output/kernel8/page-linux" "$out/transition.bin"
    python3 "$src/export_scheduler.py" extract "$sandbox/output/kernel9/sched-linux" "$out/pick.bin"
    python3 "$src/export_range.py" extract "$oldout/abi-linux" "$out/range.bin"
    for f in hello.elf probe1.elf probe2.elf probe3.elf probe4.elf probe5.elf; do
        [[ -r "$oldout/$f" ]] || fail "Missing previous Linux ELF: $f"
        cp "$oldout/$f" "$out/$f"
    done
    src="$(cd "$src" && pwd)"; out="$(cd "$out" && pwd)"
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
    echo "Created $image. Original milestone 10A kernel untouched."
fi
[[ "$mode" == --build-only ]] && exit 0
[[ -r "$image" && -r "$image.sha256" ]] || fail "Build the fixed ABI kernel first."
sha256sum -c "$image.sha256" || fail "Kernel image hash mismatch."
accel="${RATTLEOS_ACCEL:-auto}"
if [[ "$accel" == auto ]]; then
    if [[ -r /dev/kvm && -w /dev/kvm ]]; then accel=kvm; else accel=tcg; fi
fi
case "$accel" in kvm) cpu=host ;; tcg) cpu=max ;; *) fail "RATTLEOS_ACCEL must be auto, kvm, or tcg" ;; esac
echo "Booting RattleOS 0.0.7a ABI lab (64 MiB, 1 vCPU, $accel)."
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
