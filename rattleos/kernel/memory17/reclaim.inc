static int loader_reclaim(uint32_t before) {
    if(!loader_kernel_context()||!mem17_check_identity())fail("Memory reclaim context or identity");
    // CR3 has returned to the kernel, no PCID/global user entries. Destroy ALL
    // user mappings before making the supervisor alias writable again.
    for(unsigned i=0;i<USER_PAGES;i++)user_pml4[i]=user_pdpt[i]=user_pd[i]=user_pt[i]=0;
    for(unsigned i=0;i<USER_PAGES;i++)if(user_phys[i]){
        uint32_t p=user_phys[i];
        if(!allocated(p)||(i!=0&&i!=USER_PAGES-1))fail("Memory reclaim invalid frame");
        if(i==0){
            if(mem17_roles[p]==M17_SEALED&&!mem17_step(p,5,M17_STAGE))fail("Memory unseal");
            if(mem17_roles[p]!=M17_STAGE||!mem17_step(p,4,M17_NONE))fail("Code ownership release");
        }else if(mem17_roles[p]!=M17_STACK||!mem17_step(p,6,M17_NONE))fail("Stack ownership release");
        if(!free_page(p))fail("Memory physical release");
        for(unsigned j=0;j<PAGE_SIZE/4;j++)if(page_words(p)[j])fail("Memory scrub");
        user_phys[i]=0;
    }
    for(uint32_t p=FIRST;p<LAST;p++)if(mem17_roles[p])return 0;
    return loader_tables_empty()&&count_state(USED)==before&&mem17_check_identity();
}
