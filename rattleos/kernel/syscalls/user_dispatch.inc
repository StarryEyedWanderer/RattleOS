static struct irq_frame *finish_user(uint32_t kind,uint64_t result) {
    user_kind=kind;user_result=result;
    if(kind==FAULTED) user_faults++;
    if(kind==TIMEOUT) user_timeouts++;
    user_active=0;
    __asm__ volatile("mov %0,%%cr3"::"r"(kernel_cr3):"memory");
    return 0;
}
static struct irq_frame *user_interrupt(struct irq_frame *f) {
    uintptr_t frame=(uintptr_t)f,lo=(uintptr_t)user_kernel_stack,hi=(uintptr_t)user_kernel_stack_top;
    if(!user_active || frame<lo || frame>hi-sizeof *f || (uint16_t)f->cs!=0x23 || (uint16_t)f->ss!=0x1b)
        fail("Malformed ring-3 interrupt frame");
    switch(f->vector) {
    case 32:
        ticks++;task_ticks[0]++;
        if(in8(0x3fd)&1) {uart_fallback++;receive_uart();}
        eoi();
        if(ticks-user_started>=USER_BUDGET) return finish_user(TIMEOUT,0);
        break;
    case 36: uart_irqs++;receive_uart();eoi();break;
    case 39: out8(0x20,0x0b);if(in8(0x20)&0x80)eoi();break;
    case 47: out8(0xa0,0x0b);if(in8(0xa0)&0x80)out8(0xa0,0x20);eoi();break;
    case 256: // leaf has zero syscall/effect authority: fail closed.
        return finish_user(FAULTED,256);
    case 14: {
        uint64_t cr2;
        __asm__ volatile("mov %%cr2,%0":"=r"(cr2));
        // RET has consumed the sole stack word and attempted to fetch from an
        // unmapped sentinel. No executable return trampoline is injected.
        if(cr2==RETURN_SENTINEL && f->rip==RETURN_SENTINEL &&
           f->rsp==USER_TOP && f->error==0x14 && !user_pt[1])
            return finish_user(EXITED,f->rax);
        return finish_user(FAULTED,14);
    }
    default:
        return finish_user(FAULTED,f->vector);
    }
    if((f->rip<USER_BASE || f->rip>=USER_BASE+4096) && f->rip!=RETURN_SENTINEL)
        return finish_user(FAULTED,13);
    if(f->rsp<USER_STACK_LO || f->rsp>USER_TOP) return finish_user(FAULTED,13);
    f->rflags=(f->rflags&0xcd5ull)|0x202ull;
    return f;
}
