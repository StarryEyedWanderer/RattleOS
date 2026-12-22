.section .text,"ax",@progbits
.global rattle_admit
.type rattle_admit,@function
rattle_admit: .incbin "admit.bin"
.size rattle_admit,.-rattle_admit
.section .note.GNU-stack,"",@progbits
