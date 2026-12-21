/* Same return path as enter_user; argument 7 specifies the R15 stack floor.
   Load it while the original kernel stack and CR3 are active. */
.section .text,"ax",@progbits
.code64
.global enter_user_floor
.type enter_user_floor,@function
enter_user_floor:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq 56(%rsp),%r15
    movq %rsp,user_return_rsp(%rip)
    movq %rdx,%cr3
    pushq $0x1b
    pushq %rsi
    pushq $0x202
    pushq $0x23
    pushq %rdi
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
    iretq
.size enter_user_floor,.-enter_user_floor
