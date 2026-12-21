// The leaf governs phase transitions; observations and physical effects remain
// in the trusted single-CPU adapter. Reject poisons the current transaction.
extern uint32_t rattle_loader_advance(uint32_t phase,uint32_t event,uint32_t evidence);
enum loader_phase {
    L_IDLE=0,L_ADMITTED=1,L_STAGED=2,L_SEALED=3,L_ENTERED=4,L_RETURNED=5,L_RECLAIMED=6
};
struct loader_tx {uint32_t phase;};
static uint32_t loader_ready,loader_fault;
static uint64_t loader_completed,loader_rejected;
static int loader_step(struct loader_tx *t,uint32_t event,int evidence) {
    uint32_t next=rattle_loader_advance(t->phase,event,evidence?1u:0u);
    if(!next || next!=event) {t->phase=UINT32_MAX;return 0;}
    t->phase=next;return 1;
}
static int loader_kernel_context(void) {
    uint64_t cr0,cr3,flags;uint16_t cs;
    __asm__ volatile("mov %%cr0,%0; mov %%cr3,%1; pushfq; popq %2; mov %%cs,%3"
        :"=r"(cr0),"=r"(cr3),"=r"(flags),"=r"(cs)::"memory");
    const uint64_t required=(1ull<<31)|(1ull<<16)|1ull;
    return (cr0&required)==required && (rdmsr64(0xc0000080)&0xc01ull)==0xc01ull
        && cr3==kernel_cr3 && cs==8 && !(flags&0x200) && !user_active;
}
static int loader_tables_empty(void) {
    for(unsigned i=0;i<USER_PAGES;i++)
        if(user_pml4[i]||user_pdpt[i]||user_pd[i]||user_pt[i]||user_phys[i])return 0;
    return 1;
}
static int loader_mappings(int sealed,uint32_t before) {
    uint32_t code=user_phys[0],stack=user_phys[USER_PAGES-1];
    if(!allocated(code)||!allocated(stack)||code==stack||count_state(USED)!=before+2)return 0;
    const uint64_t wnx=PTE_P|PTE_U|PTE_W|PTE_NX,rx=PTE_P|PTE_U;
    for(unsigned i=0;i<USER_PAGES;i++) {
        uint64_t want_pml4=i==0?((uintptr_t)user_pdpt|PTE_P|PTE_W|PTE_U):0;
        uint64_t want_pdpt=i==0?((uintptr_t)pd|PTE_P|PTE_W):
                           i==1?((uintptr_t)user_pd|PTE_P|PTE_W|PTE_U):0;
        uint64_t want_pd=i==0?((uintptr_t)user_pt|PTE_P|PTE_W|PTE_U):0;
        uint64_t want_pt=i==0?((uint64_t)code*4096|(sealed?rx:wnx)):
                         i==USER_PAGES-1?((uint64_t)stack*4096|wnx):0;
        uint32_t want_phys=i==0?code:i==USER_PAGES-1?stack:0;
        if(user_pml4[i]!=want_pml4||user_pdpt[i]!=want_pdpt||user_pd[i]!=want_pd||
           user_pt[i]!=want_pt||user_phys[i]!=want_phys)return 0;
    }
    return 1;
}
static int loader_contents(const uint8_t *src,size_t n) {
    if(!n||n>4096||!allocated(user_phys[0])||!allocated(user_phys[USER_PAGES-1]))return 0;
    volatile uint8_t *code=(volatile uint8_t *)page_words(user_phys[0]);
    volatile uint64_t *stack=(volatile uint64_t *)page_words(user_phys[USER_PAGES-1]);
    for(size_t i=0;i<4096;i++)if(code[i]!=(i<n?src[i]:0))return 0;
    for(unsigned i=0;i<511;i++)if(stack[i])return 0;
    return stack[511]==RETURN_SENTINEL;
}
static int loader_reclaim(uint32_t before) {
    if(!loader_kernel_context())fail("Loader reclaim outside inactive kernel context");
    user_release();
    for(unsigned i=0;i<USER_PAGES;i++)if(user_phys[i])fail("Loader frame leaked");
    // Discard every inactive hierarchy entry, including injected aliases.
    for(unsigned i=0;i<USER_PAGES;i++)user_pml4[i]=user_pdpt[i]=user_pd[i]=user_pt[i]=0;
    return loader_tables_empty()&&count_state(USED)==before;
}
