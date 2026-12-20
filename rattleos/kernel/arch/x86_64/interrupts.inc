struct irq_frame *interrupt_dispatch(struct irq_frame *f) {
    if((f->cs&3)==3) return user_interrupt(f);
    uint64_t vector=f->vector,error=f->error,rip=f->rip;
    if (vector==3) { traps++; return f; }
    if (vector==32) { // PIT IRQ0, 100 Hz.
        if(!valid_frame(current,f)) {
            print("[FRAME] task=");dec(current);print(" ptr=");hex((uintptr_t)f);
            print(" CS=");hex(f->cs);print(" SS=");hex(f->ss);
            print(" RSP=");hex(f->rsp);print(" RIP=");hex(f->rip);
            print(" FLAGS=");hex(f->rflags);put('\n');
            fail("Interrupted task frame invalid");
        }
        frames[current]=f;
        ticks++; task_ticks[current]++;
        // Timer fallback drains the 16550 if its IRQ was missed.
        if(in8(0x3fd)&1) { uart_fallback++; receive_uart(); }
        uint32_t next=checked_pick(current,ready[1],ready[2]);
        if(next>=TASKS || !valid_frame(next,frames[next])) fail("Scheduler selected invalid frame");
        if(next!=current) switches++;
        current=next;
        eoi();
        return frames[next];
    }
    if (vector==36) { uart_irqs++; receive_uart(); eoi(); return f; }
    // Spurious legacy PIC interrupts: acknowledge only when indicated by ISR.
    if (vector==39) { out8(0x20,0x0b); if(in8(0x20)&0x80) eoi(); return f; }
    if (vector==47) { out8(0xa0,0x0b); if(in8(0xa0)&0x80) out8(0xa0,0x20); eoi(); return f; }
    print("\n[KERNEL PANIC] CPU exception/IRQ "); dec(vector);
    print(" error="); hex(error); print(" RIP="); hex(rip);
    if (vector==14) {
        uint64_t cr2; __asm__ volatile("mov %%cr2,%0":"=r"(cr2));
        print(" CR2="); hex(cr2);
    }
    put('\n');
    if (expect_fault && vector==6) { print("[PASS] Deliberate invalid-opcode exception caught. Halting.\n"); stop(0x12); }
    stop(0x11);
}
static void idt_init(void) {
    for (unsigned i=0;i<256;i++) {
        unsigned slot=i<32?i:i==32?32:i==36?33:i==39?34:i==47?35:36;
        uintptr_t p=exception_stubs[slot];
        idt[i]=(struct idt_entry){(uint16_t)p,8,0,0x8e,(uint16_t)(p>>16),(uint32_t)(p>>32),0};
    }
    struct idtr ptr={sizeof(idt)-1,(uintptr_t)idt};
    __asm__ volatile("lidt %0"::"m"(ptr):"memory");
    out8(0x21,0xff); out8(0xa1,0xff);
}
