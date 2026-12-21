static void irq18_stats(void) {
    irq_off();
    uint32_t a=worker_budget[1],b=worker_budget[2],u=irq18_user_left;
    uint64_t e1=worker_expired[1],e2=worker_expired[2],charged=irq18_user_charged,
             expected=irq18_expected_timeouts,ret=irq18_returns,kr=irq18_kernel_routes,ur=irq18_user_routes;
    irq_on();
    print("Worker budget ticks: 1=");dec(a);print(" 2=");dec(b);
    print(" | expirations: ");dec(e1);put('/');dec(e2);put('\n');
    print("User grant left: ");dec(u);print(" | PIT debits: ");dec(charged);
    print(" | exact returns: ");dec(ret);print(" | intentional timeouts: ");dec(expected);put('\n');
    print("Classified kernel entries: ");dec(kr);print(" | user entries: ");dec(ur);put('\n');
}
// Actual timer preemption, not an emulated model of worker execution.
static int irq18_worker_test(void) {
    irq_off();
    if(ready[1]||ready[2]||worker_budget[1]||worker_budget[2]){irq_on();return 0;}
    // A paused saved frame can be safely corrupted and restored in place.
    struct irq_frame *f=frames[1];
    if(!irq18_kernel_frame(1,f)||irq18_kernel_frame(2,f)||irq18_kernel_frame(1,0))fail("Frame bounds");
    uint64_t cs=f->cs,sp=f->rsp,flags=f->rflags;
    f->cs=0x23;
    if(irq18_kernel_frame(1,f))fail("Frame selector");
    f->cs=cs;f->rsp=UINT64_MAX;
    if(irq18_kernel_frame(1,f))fail("Frame stack pointer");
    f->rsp=sp;f->rflags=flags|(3ull<<12);
    if(irq18_kernel_frame(1,f))fail("Frame IOPL");
    f->rflags=flags;
    if(!irq18_kernel_frame(1,f)||rattle_irq_route(0,32,0,0))fail("Invalid frame route");
    uint64_t a=task_ticks[1],b=task_ticks[2],x=worker_expired[1],y=worker_expired[2];
    if(irq18_start(0,1)||irq18_start(3,1)||irq18_start(1,0)||irq18_start(2,1001)||
       !irq18_start(1,3)||!irq18_start(2,5))fail("Worker grant test");
    irq_on();wait_ticks(32);
    irq_off();
    if(ready[1]||ready[2]||worker_budget[1]||worker_budget[2]||task_ticks[1]-a!=3||
       task_ticks[2]-b!=5||worker_expired[1]-x!=1||worker_expired[2]-y!=1)fail("Worker budget exhaustion");
    a=worker_counts[1];b=worker_counts[2];
    irq_on();wait_ticks(5);irq_off();
    if(worker_counts[1]!=a||worker_counts[2]!=b)fail("Expired worker still ran");
    uint64_t old=task_ticks[2];
    if(!irq18_start(2,1))fail("Worker regrant");
    irq_on();wait_ticks(6);irq_off();
    if(ready[2]||worker_budget[2]||task_ticks[2]-old!=1||worker_expired[2]-y!=2||
       worker_counts[1]!=a)fail("Worker one-tick regrant");
    irq_on();
    print("[PASS] Saved frame bounds, selector, stack pointer and IOPL negative controls\n");
    print("[PASS] Real PIT worker grants 3/5 ticks, automatic pause, no extra ticks, one-tick regrant\n");
    return 1;
}
static int irq18_user_test(void) {
    if(active_mode!=1){print("[PASS] Strict mode does not run the user timeout test\n");return 1;}
    uint64_t faults=user_faults,timeout=user_timeouts,charged=irq18_user_charged;
    uint32_t used=count_state(USED);
    // An IRQ is already pending before IRETQ. Most guests deliver it
    // immediately; allow bounded retries if the exact verified leaf returns
    // before the CPU chooses to dispatch it. Every attempt uses the gate.
    for(unsigned i=0;i<8;i++){
        uint64_t v=0x4321,runs=user_runs,maps=exec_maps;
        irq18_test_pending=1;
        int ok=run_rfx(rfx_code_a,RFX_BYTES,1,2,0,rfx_minimum,100,20,30,&v);
        irq18_test_pending=0;
        if(user_faults!=faults||count_state(USED)!=used||!loader_tables_empty()||
           irq18_user_left||user_runs!=runs+1||exec_maps!=maps+1)return 0;
        if(!ok&&v==0x4321&&user_kind==TIMEOUT&&user_timeouts==timeout+1&&
           irq18_user_charged==charged+1){
            irq18_expected_timeouts++;
            uint64_t result=0;
            if(!run_rfx(rfx_code_b,RFX_BYTES,1,2,1,rfx_minimum,100,20,30,&result)||
               result!=30||user_faults!=faults||user_timeouts!=timeout+1||
               count_state(USED)!=used||!loader_tables_empty())return 0;
            print("[PASS] Actual pending PIT IRQ exhausted ring-3 grant; no result, frames reclaimed, next call succeeded\n");
            return 1;
        }
        if(!ok||v!=30||user_timeouts!=timeout||irq18_user_charged!=charged)return 0;
    }
    return 0;
}
static int irq18_boot_test(void) {
    if(!irq18_worker_test()||!irq18_user_test())return 0;
    print("[PASS] Proved interrupt classification and finite timer budgets; no unchecked user payload\n");
    return 1;
}
