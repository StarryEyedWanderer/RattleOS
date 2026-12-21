/* Trusted, minimal SysV x86-64 hardware adapter. No caller may bypass gate. */
.section .text.device21,"ax",@progbits
.global d21_raw_in8
.type d21_raw_in8,@function
d21_raw_in8:
    mov %edi,%edx
    xor %eax,%eax
    inb %dx,%al
    ret
.size d21_raw_in8,.-d21_raw_in8
.global d21_raw_in16
.type d21_raw_in16,@function
d21_raw_in16:
    mov %edi,%edx
    xor %eax,%eax
    inw %dx,%ax
    ret
.size d21_raw_in16,.-d21_raw_in16
.global d21_raw_out8
.type d21_raw_out8,@function
d21_raw_out8:
    mov %edi,%edx
    mov %esi,%eax
    outb %al,%dx
    ret
.size d21_raw_out8,.-d21_raw_out8
.global d21_raw_out16
.type d21_raw_out16,@function
d21_raw_out16:
    mov %edi,%edx
    mov %esi,%eax
    outw %ax,%dx
    ret
.size d21_raw_out16,.-d21_raw_out16
.global d21_raw_out32
.type d21_raw_out32,@function
d21_raw_out32:
    mov %edi,%edx
    mov %esi,%eax
    outl %eax,%dx
    ret
.size d21_raw_out32,.-d21_raw_out32
.section .note.GNU-stack,"",@progbits
