static void user_tables_init(void) {
    for(unsigned i=0;i<512;i++) {
        user_pml4[i]=user_pdpt[i]=user_pd[i]=user_pt[i]=0;
        user_phys[i]=0;
    }
    user_pml4[0]=(uintptr_t)user_pdpt|PTE_P|PTE_W|PTE_U;
    user_pdpt[0]=(uintptr_t)pd|PTE_P|PTE_W; // original identity-map, SUPERVISOR only
    user_pdpt[1]=(uintptr_t)user_pd|PTE_P|PTE_W|PTE_U;
    user_pd[0]=(uintptr_t)user_pt|PTE_P|PTE_W|PTE_U;
}
// No generic ELF loader. Only a single selected fixed leaf is loaded from the
// exact admitted package, on a fresh two-frame address space.
static int user_map_nx(uint32_t p) {
    if(p>=USER_PAGES || user_phys[p]) return 0;
    uint32_t phys=alloc_page();
    if(!phys) return 0;
    user_phys[p]=phys;
    user_pt[p]=(uint64_t)phys*4096|PTE_P|PTE_U|PTE_W|PTE_NX;
    return 1;
}
static void user_release(void) {
    for(unsigned i=0;i<USER_PAGES;i++) if(user_phys[i]) {
        user_pt[i]=0;
        if(!free_page(user_phys[i])) fail("User frame release");
        user_phys[i]=0;
    }
}
