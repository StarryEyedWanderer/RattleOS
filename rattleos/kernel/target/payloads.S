.section .text.rattle,"ax",@progbits
.balign 16
.global rattle_rfx_qualify
.type rattle_rfx_qualify,@function
rattle_rfx_qualify:
.incbin "abi.bin"
.size rattle_rfx_qualify,.-rattle_rfx_qualify
.section .rodata.rfx,"a",@progbits
.balign 16
.global rfx_code_a
.type rfx_code_a,@object
rfx_code_a:
.incbin "layout-a.bin"
.size rfx_code_a,.-rfx_code_a
.balign 16
.global rfx_code_b
.type rfx_code_b,@object
rfx_code_b:
.incbin "layout-b.bin"
.size rfx_code_b,.-rfx_code_b
.section .note.GNU-stack,"",@progbits
