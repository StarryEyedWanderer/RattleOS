static int loader_mappings(int sealed,uint32_t before) {
    uint32_t code=user_phys[0],stack=user_phys[USER_PAGES-1];
    uint32_t role=sealed?M17_SEALED:M17_STAGE;
    if(rattle_mem_pair_ok(code,stack)!=1||!allocated(code)||!allocated(stack)||
       mem17_roles[code]!=role||mem17_roles[stack]!=M17_STACK||
       count_state(USED)!=before+2||!mem17_check_identity())return 0;
    for(uint32_t p=FIRST;p<LAST;p++)
        if(p!=code&&p!=stack&&mem17_roles[p])return 0;
    for(unsigned i=0;i<USER_PAGES;i++){
        uint64_t want_pml4=i==0?((uintptr_t)user_pdpt|PTE_P|PTE_W|PTE_U):0;
        uint64_t want_pdpt=i==0?((uintptr_t)pd|PTE_P|PTE_W):
                           i==1?((uintptr_t)user_pd|PTE_P|PTE_W|PTE_U):0;
        uint64_t want_pd=i==0?((uintptr_t)user_pt|PTE_P|PTE_W|PTE_U):0;
        uint64_t want_pt=i==0?mem17_pte(code,role,1):
                         i==USER_PAGES-1?mem17_pte(stack,M17_STACK,2):0;
        uint32_t want_phys=i==0?code:i==USER_PAGES-1?stack:0;
        if(user_pml4[i]!=want_pml4||user_pdpt[i]!=want_pdpt||user_pd[i]!=want_pd||
           user_pt[i]!=want_pt||user_phys[i]!=want_phys)return 0;
    }
    return 1;
}
