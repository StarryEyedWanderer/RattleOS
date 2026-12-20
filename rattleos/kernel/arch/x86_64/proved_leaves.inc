.section .text.rattle,"ax",@progbits
.balign 16
.global rattle_transition
.type rattle_transition,@function
rattle_transition:
.incbin "transition.bin"
.size rattle_transition,.-rattle_transition

.balign 16
.global rattle_pick
.type rattle_pick,@function
rattle_pick:
.incbin "pick.bin"
.size rattle_pick,.-rattle_pick

.balign 16
.global rattle_admit
.type rattle_admit,@function
rattle_admit:
.incbin "admit.bin"
.size rattle_admit,.-rattle_admit

