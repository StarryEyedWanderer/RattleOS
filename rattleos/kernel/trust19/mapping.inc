// Included after mem17_eq/mem17_pte and before mem17_roots.
// Only the bootstrap phase may install these fixed single-CPU mappings.
extern uint64_t rattle_boot_kernel_flags(uint32_t,uint32_t,uint32_t,uint32_t);
extern const uint8_t __kernel_start[],__kernel_text_end[],__kernel_ro_end[],__kernel_end[];
extern const uint8_t trust19_ro_probe[],trust19_nx_target[],trust19_nx_resume[];
extern void trust19_probe_nx(uintptr_t);
static uint64_t trust19_low[512] __attribute__((aligned(4096)));
static uint32_t trust19_sealed;
static volatile uint32_t trust19_nx_pending,trust19_nx_faults;
static uint32_t trust19_wp_faults;
static int trust19_layout(void) {
    uintptr_t a=(uintptr_t)__kernel_start,b=(uintptr_t)__kernel_text_end,
              c=(uintptr_t)__kernel_ro_end,d=(uintptr_t)__kernel_end;
    return a==0x100000&&a<b&&b<c&&c<d&&d<=0x200000&&
        !((a|b|c|d)&4095)&&
        (uintptr_t)trust19_low>=c&&(uintptr_t)trust19_low<=d-sizeof trust19_low&&
        !((uintptr_t)trust19_low&4095);
}
static uint64_t trust19_expected(uint32_t p) {
    uint64_t f=rattle_boot_kernel_flags(p,(uintptr_t)__kernel_text_end/4096,
             (uintptr_t)__kernel_ro_end/4096,(uintptr_t)__kernel_end/4096);
    return f?((uint64_t)p*4096|f):0;
}
static int trust19_install_low(void) {
    if(trust19_sealed||!loader_kernel_context()||!trust19_layout())return 0;
    for(uint32_t p=0;p<512;p++)trust19_low[p]=trust19_expected(p);
    // The current RIP and all kernel structures are inside the admitted image.
    pd[0]=(uintptr_t)trust19_low|3;
    for(unsigned i=8;i<32;i++)pd[i]=0;
    trust19_sealed=1;
    return 1; // mem17_setup performs the CR3 reload and complete walk audit
}
static int trust19_check_low(void) {
    if(!trust19_sealed||!trust19_layout())return 0;
    for(uint32_t p=0;p<512;p++)
        if(!mem17_eq(trust19_low[p],trust19_expected(p)))return 0;
    return 1;
}
// Only the exact data-fetch fault can resume the fixed NX probe.
static int trust19_nx_matches(struct irq_frame *f) {
    if(!trust19_nx_pending||f->vector!=14||f->error!=0x11||f->cs!=8||user_active||
       f->rip!=(uintptr_t)trust19_nx_target)return 0;
    uint64_t cr2;__asm__ volatile("mov %%cr2,%0":"=r"(cr2));
    return cr2==(uintptr_t)trust19_nx_target;
}
static int trust19_nx_recover(struct irq_frame *f) {
    if(!trust19_nx_matches(f))return 0;
    trust19_nx_pending=0;trust19_nx_faults++;
    f->rip=(uintptr_t)trust19_nx_resume;
    return 1;
}
