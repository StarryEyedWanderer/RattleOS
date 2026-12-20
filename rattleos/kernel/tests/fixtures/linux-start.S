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
