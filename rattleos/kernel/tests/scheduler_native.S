.text
.balign 16
.global rattle_pick
.type rattle_pick,@function
rattle_pick:
.incbin "pick.bin"
.size rattle_pick,.-rattle_pick
.section .note.GNU-stack,"",@progbits
