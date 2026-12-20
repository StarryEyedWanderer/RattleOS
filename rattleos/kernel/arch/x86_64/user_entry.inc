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
