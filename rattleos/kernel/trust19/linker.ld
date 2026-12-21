/* Page-aligned permission regions, checked independently after linking. */
OUTPUT_FORMAT(elf64-x86-64)
OUTPUT_ARCH(i386:x86-64)
ENTRY(_start)
PHDRS {
    text PT_LOAD FLAGS(5);
    data PT_LOAD FLAGS(6);
}
SECTIONS {
    . = 0x100000;
    __kernel_start = .;
    .multiboot ALIGN(4) : { KEEP(*(.multiboot)) } :text
    .text ALIGN(16) : { *(.text.boot) *(.text.rattle) *(.text*) } :text
    . = ALIGN(4096);
    __kernel_text_end = .;
    .rodata ALIGN(4096) : { *(.rodata*) } :text
    . = ALIGN(4096);
    __kernel_ro_end = .;
    .data ALIGN(4096) : { *(.data*) } :data
    .bss ALIGN(4096) (NOLOAD) : { *(.bss*) *(COMMON) } :data
    . = ALIGN(4096);
    __kernel_end = .;
    ASSERT(__kernel_end <= 0x200000, "Boot harness overlaps page pool")
    ASSERT(__kernel_start < __kernel_text_end && __kernel_text_end < __kernel_ro_end && __kernel_ro_end < __kernel_end, "Empty kernel permission region")
    /DISCARD/ : { *(.note*) *(.eh_frame*) *(.comment*) }
}
