struct irq_frame *interrupt_dispatch(struct irq_frame *f) {
    if((f->cs&3)==3)return user_interrupt(f);
    uint64_t vector=f->vector,error=f->error,rip=f->rip;
    int observed=irq18_quiet()&&!user_active&&irq18_kernel_frame(current,f);
    uint32_t action=rattle_irq_route((uint32_t)(f->cs&3),vector,observed?1u:0u,
                                    observed&&mem17_probe_matches(f)?1u:0u);
    irq18_kernel_routes++;
    if(action==IRQ18_WP){
        if(!mem17_probe_exception(f))fail("WP classifier/observation disagreement");
        return f;
    }
    if(action==IRQ18_BREAK){traps++;return f;}
    if(action==IRQ18_TIMER){
        if(error||!valid_frame(current,f))fail("Interrupted task frame invalid");
        frames[current]=f;ticks++;task_ticks[current]++;
        irq18_charge_worker(current);
        if(in8(0x3fd)&1){uart_fallback++;receive_uart();}
        // Existing exact, separately proved round-robin selector.
        if(ready[1]!=(worker_budget[1]!=0)||ready[2]!=(worker_budget[2]!=0))
            fail("Worker ready/budget invariant");
        uint32_t next=checked_pick(current,ready[1],ready[2]);
        if(next>=TASKS||!valid_frame(next,frames[next])||!irq18_kernel_frame(next,frames[next]))
            fail("Scheduler selected invalid frame");
        if(next!=current)switches++;
        current=next;eoi();return frames[next];
    }
    if(action==IRQ18_UART){if(error)fail("UART error code");uart_irqs++;receive_uart();eoi();return f;}
    if(action==IRQ18_SPURIOUS7){out8(0x20,0x0b);if(in8(0x20)&0x80)eoi();return f;}
    if(action==IRQ18_SPURIOUS15){out8(0xa0,0x0b);if(in8(0xa0)&0x80)out8(0xa0,0x20);eoi();return f;}
    print("\n[KERNEL PANIC] CPU exception/IRQ ");dec(vector);
    print(" error=");hex(error);print(" RIP=");hex(rip);put('\n');
    if(observed&&expect_fault&&vector==6){print("[PASS] Deliberate invalid-opcode exception caught. Halting.\n");stop(0x12);}
    stop(0x11);
}
// Same audited IDT setup as the previous profile (generated include).
#include "idt18.inc"
