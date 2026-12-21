.section .text,"ax",@progbits
.global rfx_native_call
.type rfx_native_call,@function
rfx_native_call:
    pushq %r15
    leaq -24(%rsp),%r15
    movq %rdi,%rax
    movq %rsi,%rdi
    movq %rdx,%rsi
    movq %rcx,%rdx
    call *%rax
    popq %r15
    ret
.size rfx_native_call,.-rfx_native_call
.balign 4096
.global native_a
native_a:
.incbin "layout-a.bin"
.balign 4096
.global native_b
native_b:
.incbin "layout-b.bin"
.section .note.GNU-stack,"",@progbits
