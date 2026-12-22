// Exact two-call development fixture. SysV input: nr, arg0, arg1.
// R8 saves the request number; SYSCALL/IRET clobbers RCX/R11 and returns RAX.
// The admitted trace validates both continuation PCs and all request registers.
.section .rodata.sys22,"a",@progbits
.code64
.global sys22_shim
.type sys22_shim,@object
sys22_shim:
    mov %rdi,%rax
    mov %rsi,%rdi
    mov %rdx,%rsi
    mov %rax,%r8
    syscall
    mov %r8,%rax
    syscall
    ret
.size sys22_shim,.-sys22_shim
.section .note.GNU-stack,"",@progbits
