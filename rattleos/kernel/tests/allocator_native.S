.text
.balign 16
.global rattle_transition
.type rattle_transition,@function
rattle_transition:
.incbin "transition.bin"
.size rattle_transition,.-rattle_transition
.section .note.GNU-stack,"",@progbits
