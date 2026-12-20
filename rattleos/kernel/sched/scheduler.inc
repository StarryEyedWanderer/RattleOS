static void scheduler_init(void) {
    for(uint32_t id=1;id<TASKS;id++)
        frames[id]=make_frame(worker_stacks[id-1],id,(uintptr_t)worker_entry);
}
static void wait_ticks(uint64_t n) {
    uint64_t start=ticks;
    while(ticks-start<n) __asm__ volatile("hlt":::"memory");
}
static int scheduler_test(void) {
    irq_off();
    uint32_t old1=ready[1],old2=ready[2];
    uint64_t a=worker_counts[1],b=worker_counts[2],t1=task_ticks[1],t2=task_ticks[2];
    ready[1]=ready[2]=1;
    irq_on();
    wait_ticks(12);
    irq_off();
    int ok=(worker_counts[1]>a && worker_counts[2]>b &&
            task_ticks[1]>=t1+2 && task_ticks[2]>=t2+2);
    a=worker_counts[1]; b=worker_counts[2];
    ready[1]=0;
    irq_on();
    wait_ticks(6);
    irq_off();
    ok=ok && worker_counts[1]==a && worker_counts[2]>b;
    a=worker_counts[1]; b=worker_counts[2];
    ready[2]=0;
    irq_on();
    wait_ticks(4);
    irq_off();
    ok=ok && worker_counts[1]==a && worker_counts[2]==b;
    // Resume the saved worker-1 context after it was paused, while 2 stays paused.
    ready[1]=1;
    irq_on();
    wait_ticks(6);
    irq_off();
    ok=ok && worker_counts[1]>a && worker_counts[2]==b;
    ready[1]=old1; ready[2]=old2;
    irq_on();
    return ok;
}
static void jobs(void) {
    uint64_t work[TASKS],run[TASKS],t,sw,irq,fall; uint32_t enabled[TASKS],dropped;
    irq_off();
    for(unsigned i=0;i<TASKS;i++) {work[i]=worker_counts[i];run[i]=task_ticks[i];enabled[i]=ready[i];}
    t=ticks;sw=switches;irq=uart_irqs;fall=uart_fallback;dropped=rx.dropped;
    irq_on();
    print("ID  STATE   TIMER TICKS   WORK ITERATIONS\n");
    for(unsigned i=0;i<TASKS;i++) {
        dec(i); print(i==0?"   SHELL   ":enabled[i]?"   READY   ":"   PAUSED  ");
        dec(run[i]); print("    "); if(i==0) print("-"); else dec(work[i]); put('\n');
    }
    print("Timer ticks: "); dec(t); print(" | switches: "); dec(sw);
    print(" | UART IRQs: "); dec(irq); print(" | UART timer drains: "); dec(fall);
    print(" | input dropped: "); dec(dropped); put('\n');
}
