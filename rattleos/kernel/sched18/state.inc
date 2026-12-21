// Single-CPU scheduling and interrupt accounting. Every start gets a finite
// grant (1..1000 serviced PIT ticks); shell slot 0 is not a worker.
extern uint32_t rattle_irq_worker_grant(uint32_t,uint32_t);
extern uint32_t rattle_irq_budget_after(uint32_t);
extern uint32_t rattle_irq_route(uint32_t,uint64_t,uint32_t,uint32_t);
static volatile uint32_t worker_budget[TASKS];
static volatile uint64_t worker_expired[TASKS];
static uint32_t irq18_user_left,irq18_test_pending;
static uint64_t irq18_user_charged,irq18_expected_timeouts,irq18_returns;
static uint64_t irq18_kernel_routes,irq18_user_routes;
enum { IRQ18_FATAL=0,IRQ18_BREAK=1,IRQ18_TIMER=2,IRQ18_UART=3,
       IRQ18_SPURIOUS7=4,IRQ18_SPURIOUS15=5,IRQ18_WP=6,IRQ18_RETURN=7,IRQ18_USERFAULT=8 };
static int irq18_quiet(void) {
    uint64_t flags;__asm__ volatile("pushfq; popq %0":"=r"(flags)::"memory");
    return !(flags&0x200);
}
static int irq18_kernel_frame(uint32_t id,struct irq_frame *f) {
    if(id>=TASKS||!f)return 0;
    uintptr_t lo=id==0?(uintptr_t)stack_bottom:(uintptr_t)worker_stacks[id-1]+8;
    uintptr_t hi=id==0?(uintptr_t)stack_top:(uintptr_t)worker_stacks[id-1]+STACK_BYTES;
    uintptr_t p=(uintptr_t)f;
    if(p<lo||p>hi-sizeof(*f)||(p&7))return 0;
    if((uint16_t)f->cs!=8||(uint16_t)f->ss!=0x10||f->rsp<p+sizeof(*f)||f->rsp>hi||
       f->rsp-p-sizeof(*f)>15||!(f->rflags&2)||(f->rflags&((3ull<<12)|(1ull<<14)|(1ull<<17))))return 0;
    if(id&&*(uint64_t *)worker_stacks[id-1]!=GUARD)return 0;
    return 1;
}
// Called by shell/tests with IRQs disabled. No direct start without a grant.
static int irq18_start(uint32_t id,uint32_t amount) {
    uint32_t grant=rattle_irq_worker_grant(id,amount);
    if(!grant)return 0;
    if(id<1||id>=TASKS||grant!=amount||grant>1000||current!=0||!irq18_quiet())fail("Worker grant adapter");
    if(!valid_frame(id,frames[id])||!irq18_kernel_frame(id,frames[id]))return 0;
    worker_budget[id]=grant;ready[id]=1;
    return 1;
}
static void irq18_stop(uint32_t id) {
    if(id<1||id>=TASKS||current!=0||!irq18_quiet())fail("Worker stop adapter");
    ready[id]=0;worker_budget[id]=0;
}
static void irq18_charge_worker(uint32_t id) {
    if(!irq18_quiet())fail("Worker debit outside IRQ gate");
    if(!id)return; // shell is privileged, not a budgeted worker
    if(id>=TASKS||!ready[id]||!worker_budget[id])fail("Running worker without grant");
    uint32_t before=worker_budget[id],after=rattle_irq_budget_after(before);
    if(after>=before||before-after!=1)fail("Worker tick debit");
    worker_budget[id]=after;
    if(!after){ready[id]=0;worker_expired[id]++;}
}
