.section .data,"aw",@progbits
.balign 8
.global gdt
gdt:
    .quad 0
    .quad 0x00af9a000000ffff
    .quad 0x00cf92000000ffff
    .quad 0x00cff2000000ffff /* ring 3 data, selector 0x1b */
    .quad 0x00affa000000ffff /* ring 3 code, selector 0x23 */
    .quad 0,0               /* 64-bit TSS descriptor, selector 0x28 */
gdt_end:
gdt_ptr:
    .word gdt_end-gdt-1
    .long gdt
.section .rodata,"a",@progbits
.balign 8
.global exception_stubs
exception_stubs:
    .quad isr0
    .quad isr1
    .quad isr2
    .quad isr3
    .quad isr4
    .quad isr5
    .quad isr6
    .quad isr7
    .quad isr8
    .quad isr9
    .quad isr10
    .quad isr11
    .quad isr12
    .quad isr13
    .quad isr14
    .quad isr15
    .quad isr16
    .quad isr17
    .quad isr18
    .quad isr19
    .quad isr20
    .quad isr21
    .quad isr22
    .quad isr23
    .quad isr24
    .quad isr25
    .quad isr26
    .quad isr27
    .quad isr28
    .quad isr29
    .quad isr30
    .quad isr31
    .quad isr32
    .quad isr36
    .quad isr39
    .quad isr47
    .quad isr255
.section .data,"aw",@progbits
.balign 4
mb_info: .long 0
.section .bss,"aw",@nobits
.balign 4096
page_tables:
pml4: .skip 4096
pdpt: .skip 4096
 .global pd
pd: .skip 4096
.balign 16
 .global stack_bottom,stack_top
stack_bottom: .skip 32768
stack_top:
.balign 16
.global user_kernel_stack,user_kernel_stack_top
user_kernel_stack: .skip 32768
user_kernel_stack_top:
.balign 8
user_return_rsp: .skip 8
syscall_user_rsp: .skip 8
