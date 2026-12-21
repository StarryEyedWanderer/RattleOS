.section .text,"ax",@progbits
.global trust19_probe_nx,trust19_nx_resume
.type trust19_probe_nx,@function
trust19_probe_nx:
    jmp *%rdi
trust19_nx_resume:
    ret
.size trust19_probe_nx,.-trust19_probe_nx
.section .rodata,"a",@progbits
.global trust19_ro_probe
trust19_ro_probe:
    .byte 0xa5
.section .data,"aw",@progbits
.global trust19_nx_target
trust19_nx_target:
    /* Never admitted as code. If NX is broken, UD2 fails closed. */
    .byte 0x0f,0x0b
.section .note.GNU-stack,"",@progbits
