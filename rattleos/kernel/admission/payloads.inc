.section .rodata,"a",@progbits
.balign 16
.global rpk_start,rpk_end
rpk_start: .incbin "reference.rpk"
rpk_end:
.global raw_elf_start,raw_elf_end
raw_elf_start: .incbin "hello.elf"
raw_elf_end:
