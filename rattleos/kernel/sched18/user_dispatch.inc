// Independently check privilege and frame origin before consulting the proved
// classifier. This bridge and the physical observations remain trusted C.
static struct irq_frame *finish_user(uint32_t kind,uint64_t result) {
    user_kind=kind;user_result=result;
    if(kind==FAULTED) user_faults++;
    if(kind==TIMEOUT) user_timeouts++;
    irq18_user_left=0;
    user_active=0;
    __asm__ volatile("mov %0,%%cr3"::"r"(kernel_cr3):"memory");
    return 0;
}
static int irq18_user_context(struct irq_frame *f) {
    uintptr_t p=(uintptr_t)f,lo=(uintptr_t)user_kernel_stack,hi=(uintptr_t)user_kernel_stack_top;
    uint64_t cr3;__asm__ volatile("mov %%cr3,%0":"=r"(cr3));
    return irq18_quiet()&&user_active&&current==0&&irq18_user_left&&cr3==(uintptr_t)user_pml4&&
        p>=lo&&p<=hi-sizeof(*f)&&!(p&7)&&(uint16_t)f->cs==0x23&&(uint16_t)f->ss==0x1b;
}
static int irq18_exact_return(struct irq_frame *f) {
    if(f->vector!=14)return 0;
    uint64_t cr2;__asm__ volatile("mov %%cr2,%0":"=r"(cr2));
    return cr2==RETURN_SENTINEL&&f->rip==RETURN_SENTINEL&&f->rsp==USER_TOP&&
           f->error==0x14&&!user_pt[1];
}
static struct irq_frame *user_interrupt(struct irq_frame *f) {
    int observed=irq18_user_context(f);
    uint32_t action=rattle_irq_route(3,f->vector,observed?1u:0u,
                                    observed&&irq18_exact_return(f)?1u:0u);
    if(!action)fail("Malformed ring-3 interrupt frame");
    irq18_user_routes++;
    switch(action) {
    case IRQ18_TIMER: {
        if(f->error)fail("Timer error code");
        ticks++;task_ticks[0]++;irq18_user_charged++;
        if(in8(0x3fd)&1){uart_fallback++;receive_uart();}
        eoi();
        uint32_t before=irq18_user_left,after=rattle_irq_budget_after(before);
        if(after>=before||before-after!=1)fail("User tick debit");
        irq18_user_left=after;
        if(!after)return finish_user(TIMEOUT,0);
        break;
    }
    case IRQ18_UART: if(f->error)fail("UART error code");uart_irqs++;receive_uart();eoi();break;
    case IRQ18_SPURIOUS7: out8(0x20,0x0b);if(in8(0x20)&0x80)eoi();break;
    case IRQ18_SPURIOUS15: out8(0xa0,0x0b);if(in8(0xa0)&0x80)out8(0xa0,0x20);eoi();break;
    case IRQ18_RETURN: irq18_returns++;return finish_user(EXITED,f->rax);
    case IRQ18_USERFAULT: return finish_user(FAULTED,f->vector);
    default: fail("User classifier produced kernel action");
    }
    // Resume only in the mapped code page (or at the fault-return sentinel).
    if((f->rip<USER_BASE||f->rip>=USER_BASE+4096)&&f->rip!=RETURN_SENTINEL)
        return finish_user(FAULTED,13);
    if(f->rsp<USER_STACK_LO||f->rsp>USER_TOP)return finish_user(FAULTED,13);
    f->rflags=(f->rflags&0xcd5ull)|0x202ull;
    return f;
}
