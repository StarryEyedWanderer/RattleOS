.section .text.rattle,"ax",@progbits
.balign 16
.global rattle_loader_advance
.type rattle_loader_advance,@function
rattle_loader_advance:
.incbin "loader.bin"
.size rattle_loader_advance,.-rattle_loader_advance
.section .note.GNU-stack,"",@progbits
