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
