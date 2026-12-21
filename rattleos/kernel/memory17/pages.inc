// Fixed single-CPU pool, 2–16 MiB. All seven supervisor PDEs are split.
// Kernel low memory and mappings outside this pool remain trusted.
extern uint64_t pml4[],pdpt[];
extern uint32_t rattle_mem_owner_step(uint32_t,uint32_t,uint32_t,uint32_t);
extern uint64_t rattle_mem_flags(uint32_t);
extern uint32_t rattle_mem_pair_ok(uint32_t,uint32_t);
extern void mem17_probe_write(uintptr_t,uint8_t);
extern const uint8_t mem17_fault_site[],mem17_fault_resume[];
static uint64_t mem17_direct[7][512] __attribute__((aligned(4096)));
static uint32_t mem17_ready;
static volatile uint32_t mem17_probe_pending,mem17_wp_faults;
static volatile uintptr_t mem17_probe_address;
#define MEM17_ADDR_MASK 0x000ffffffffff000ull
enum { M17_NONE=0,M17_STAGE=1,M17_SEALED=2,M17_STACK=3 };
static uint64_t mem17_pte(uint32_t p,uint32_t role,uint32_t view) {
    if(p<FIRST||p>=LAST||role>3||view>2)return 0;
    uint64_t f=rattle_mem_flags(role*4+view);
    return f?((uint64_t)p*PAGE_SIZE|f):0;
}
static uint64_t *mem17_alias(uint32_t p) {return &mem17_direct[(p-FIRST)/512][(p-FIRST)%512];}
// Accessed and dirty can be set asynchronously by the page walker on present
// entries. No other bit (including U, W, NX, PS, global, or address) is ignored.
static int mem17_eq(uint64_t actual,uint64_t want) {
    return want ? (actual&~0x60ull)==want : actual==0;
}
static int mem17_roots(int split) {
    uint64_t cr4;__asm__ volatile("mov %%cr4,%0":"=r"(cr4));
    if(!loader_kernel_context()||kernel_cr3!=(uintptr_t)pml4||
       !(cr4&0x20)||(cr4&((1ull<<12)|(1ull<<17))))return 0; // no LA57 or PCID
    for(unsigned i=0;i<512;i++){
        uint64_t p=i==0?((uintptr_t)pdpt|3):0;
        uint64_t q=i==0?((uintptr_t)pd|3):0;
        uint64_t d=i<32?((uint64_t)i*0x200000|0x83):0;
        if(split&&i>=1&&i<=7)d=(uintptr_t)mem17_direct[i-1]|3;
        if(!mem17_eq(pml4[i],p)||!mem17_eq(pdpt[i],q)||!mem17_eq(pd[i],d))return 0;
    }
    return 1;
}
static int mem17_check_identity(void) {
    if(!mem17_ready||!mem17_roots(1))return 0;
    for(uint32_t p=FIRST;p<LAST;p++){
        uint32_t r=mem17_roles[p];
        if(r>3||(r&&!allocated(p))||!mem17_eq(*mem17_alias(p),mem17_pte(p,r,0)))return 0;
    }
    return 1;
}
static int mem17_setup(void) {
    if(!mem17_roots(0)||count_state(USED))return 0;
    for(uint32_t p=FIRST;p<LAST;p++)*mem17_alias(p)=mem17_pte(p,M17_NONE,0);
    for(unsigned i=1;i<=7;i++)pd[i]=(uintptr_t)mem17_direct[i-1]|3;
    __asm__ volatile("mov %0,%%cr3"::"r"(kernel_cr3):"memory");
    mem17_ready=1;
    return mem17_check_identity();
}
static int mem17_no_user_alias(uint32_t p) {
    for(unsigned i=0;i<USER_PAGES;i++)
        if((user_pt[i]&PTE_P)&&(user_pt[i]&MEM17_ADDR_MASK)==(uint64_t)p*PAGE_SIZE)return 0;
    return 1;
}
static int mem17_step(uint32_t p,uint32_t event,uint32_t want) {
    if(!mem17_ready||!allocated(p)||want>3)return 0;
    uint32_t old=mem17_roles[p];
    int quiet=loader_kernel_context(),unmapped=mem17_no_user_alias(p);
    if(old>3||rattle_mem_owner_step(old,event,quiet?1u:0u,unmapped?1u:0u)!=want+1||
       !mem17_eq(*mem17_alias(p),mem17_pte(p,old,0)))return 0;
    uint64_t next=mem17_pte(p,want,0);
    if(!next)return 0;
    *mem17_alias(p)=next;
    __asm__ volatile("invlpg (%0)"::"r"((uintptr_t)p*PAGE_SIZE):"memory");
    mem17_roles[p]=(uint8_t)want;
    return 1;
}
static void user_tables_init(void) {
    for(unsigned i=0;i<USER_PAGES;i++){
        user_pml4[i]=user_pdpt[i]=user_pd[i]=user_pt[i]=0;user_phys[i]=0;
    }
    user_pml4[0]=(uintptr_t)user_pdpt|PTE_P|PTE_W|PTE_U;
    user_pdpt[0]=(uintptr_t)pd|PTE_P|PTE_W;
    user_pdpt[1]=(uintptr_t)user_pd|PTE_P|PTE_W|PTE_U;
    user_pd[0]=(uintptr_t)user_pt|PTE_P|PTE_W|PTE_U;
}
static int user_map_nx(uint32_t slot) {
    if((slot!=0&&slot!=USER_PAGES-1)||user_phys[slot]||user_pt[slot])return 0;
    uint32_t p=alloc_page(),role=slot==0?M17_STAGE:M17_STACK;
    if(!p)return 0;
    if(!mem17_step(p,slot==0?1:2,role)){
        if(!free_page(p))fail("Ownership acquire rollback");
        return 0;
    }
    user_phys[slot]=p;
    user_pt[slot]=mem17_pte(p,role,slot==0?1:2);
    return 1;
}
static int mem17_seal_code(void) {
    uint32_t p=user_phys[0];
    if(!allocated(p)||mem17_roles[p]!=M17_STAGE||
       user_pt[0]!=mem17_pte(p,M17_STAGE,1))return 0;
    // Remove the writable user mapping before lowering supervisor permissions.
    user_pt[0]=0;
    if(!mem17_step(p,3,M17_SEALED))return 0;
    user_pt[0]=mem17_pte(p,M17_SEALED,1);
    return 1;
}
// This is the only recoverable supervisor page fault: the deliberately
// attempted same-byte store, at the exact assembly site, to the exact address.
static int mem17_probe_exception(struct irq_frame *f) {
    if(!mem17_probe_pending||f->vector!=14||f->error!=3||f->cs!=8||
       f->rip!=(uintptr_t)mem17_fault_site||user_active)return 0;
    uint64_t cr2;__asm__ volatile("mov %%cr2,%0":"=r"(cr2));
    if(cr2!=mem17_probe_address)return 0;
    mem17_probe_pending=0;mem17_wp_faults++;
    f->rip=(uintptr_t)mem17_fault_resume;
    return 1;
}
static int mem17_test_write(uint32_t p) {
    if(!loader_kernel_context()||!allocated(p)||mem17_roles[p]!=M17_SEALED||
       !mem17_eq(*mem17_alias(p),mem17_pte(p,M17_SEALED,0)))return 0;
    uintptr_t addr=(uintptr_t)p*PAGE_SIZE;
    uint8_t byte=*(volatile uint8_t *)addr;
    uint32_t before=mem17_wp_faults;
    mem17_probe_address=addr;mem17_probe_pending=1;
    mem17_probe_write(addr,byte);
    if(mem17_probe_pending){mem17_probe_pending=0;return 0;}
    return mem17_wp_faults==before+1&&*(volatile uint8_t *)addr==byte;
}
