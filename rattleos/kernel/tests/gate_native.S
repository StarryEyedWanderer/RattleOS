.text
.global rattle_admit
.type rattle_admit,@function
rattle_admit: .incbin "admit.bin"
.size rattle_admit,.-rattle_admit
.global ref_status
.type ref_status,@function
ref_status: .incbin "reference.rpk",278149,39
.size ref_status,.-ref_status
.global ref_after
.type ref_after,@function
ref_after: .incbin "reference.rpk",278197,37
.size ref_after,.-ref_after
.section .rodata,"a",@progbits
.global rpk_start,rpk_end,raw_elf_start,raw_elf_end
rpk_start: .incbin "reference.rpk"
rpk_end:
raw_elf_start: .incbin "hello.elf"
raw_elf_end:
.section .note.GNU-stack,"",@progbits
