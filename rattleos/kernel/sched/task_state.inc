static volatile uint32_t ready[TASKS]={1,0,0};
static uint32_t current;
static volatile uint64_t ticks, switches, task_ticks[TASKS];
volatile uint64_t worker_counts[TASKS];
static uint8_t worker_stacks[2][STACK_BYTES] __attribute__((aligned(16)));
static struct irq_frame *frames[TASKS];
extern void worker_entry(void);
extern uint8_t stack_bottom[],stack_top[];

__attribute__((noreturn)) void worker_corruption(void) {
    fail("Worker register or stack sentinel corrupted");
}
static int valid_frame(uint32_t id,struct irq_frame *f) {
    if(id>=TASKS || !f) return 0;
    uintptr_t lo=id==0?(uintptr_t)stack_bottom:(uintptr_t)worker_stacks[id-1]+8;
    uintptr_t hi=id==0?(uintptr_t)stack_top:(uintptr_t)worker_stacks[id-1]+STACK_BYTES;
    uintptr_t p=(uintptr_t)f;
    if(p<lo || p>hi-sizeof(*f)) return 0;
    if((uint16_t)f->cs!=8 || (uint16_t)f->ss!=0x10 || f->rsp<lo || f->rsp>hi || !(f->rflags&0x200)) return 0;
    if(id!=0 && *(uint64_t *)worker_stacks[id-1]!=GUARD) return 0;
    return 1;
}
