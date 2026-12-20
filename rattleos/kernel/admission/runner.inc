static void wait_ticks(uint64_t n);
static int run_candidate(const uint8_t *pkg,size_t len,uint32_t requested_mode,uint32_t quota,
                         unsigned which,uint64_t a,uint64_t b,uint64_t c,uint64_t *result) {
    // Single CPU; interrupts disabled during hash, frame allocation, copy and
    // sealing. The candidate is either static kernel rodata or private fixture.
    irq_off();
    uint32_t before=count_state(USED),free_frames=count_state(FREE);
    uint32_t grant=quota<free_frames?quota:free_frames;
    uint32_t mode=active_mode==1?requested_mode:0;
    uint64_t runs_before=user_runs,maps_before=exec_maps;
    if(which>1 || !gate_decision(pkg,len,mode,grant)) {
        user_denied++;
        if(count_state(USED)!=before || user_runs!=runs_before || exec_maps!=maps_before)
            fail("Denied execution changed frame or entry state");
        irq_on();
        print("[DENY] No executable mapping: ");
        if(mode!=1)print("strict mode locked");
        else if(grant<2)print("two-frame grant required");
        else print("unrecognized package identity or leaf");
        put('\n');
        return 0;
    }
    // Gate has approved this exact immutable candidate under development policy.
    uint32_t old1=ready[1],old2=ready[2];ready[1]=ready[2]=0;
    user_tables_init();
    user_kind=LOAD_FAILED;user_result=0;
    if(user_map_nx(0) && user_map_nx(USER_PAGES-1)) {
        size_t off=which?LEAF_AFTER_OFF:LEAF_STATUS_OFF;
        size_t n=which?LEAF_AFTER_LEN:LEAF_STATUS_LEN;
        if(off>len || n>len-off || n>4096)fail("Approved leaf outside package");
        volatile uint8_t *dst=(volatile uint8_t *)page_words(user_phys[0]);
        for(size_t i=0;i<n;i++)dst[i]=pkg[off+i];
        for(size_t i=0;i<n;i++)if(dst[i]!=pkg[off+i])fail("Copied instruction mismatch");
        volatile uint64_t *stack=(volatile uint64_t *)page_words(user_phys[USER_PAGES-1]);
        stack[511]=RETURN_SENTINEL;
        if((user_pt[0]&(PTE_NX|PTE_W))!=(PTE_NX|PTE_W) ||
           (user_pt[USER_PAGES-1]&(PTE_NX|PTE_W))!=(PTE_NX|PTE_W) ||
           user_pt[1] || count_state(USED)!=before+2)fail("Invalid staging mappings");
        // W^X: drop W and NX in a single PTE write before loading this CR3.
        user_pt[0]=(uint64_t)user_phys[0]*4096|PTE_P|PTE_U;
        exec_maps++;
        if((user_pt[0]&(PTE_W|PTE_NX))!=0)fail("Executable page permission");
        user_runs++;user_active=1;user_started=ticks;
        enter_user(USER_BASE,USER_TOP-8,(uintptr_t)user_pml4,a,b,c);
        if(user_active)fail("Unexpected user return");
        uint16_t ss,cs;uint64_t flags,cr3;
        __asm__ volatile("mov %%ss,%0; mov %%cs,%1; pushfq; popq %2; mov %%cr3,%3"
            :"=r"(ss),"=r"(cs),"=r"(flags),"=r"(cr3)::"memory");
        if(ss!=0x10||cs!=8||(flags&0x200)||cr3!=kernel_cr3)fail("Incorrect kernel return state");
    }
    user_release();
    for(unsigned i=0;i<USER_PAGES;i++)if(user_pt[i]||user_phys[i])fail("Mapping not reclaimed");
    if(count_state(USED)!=before)fail("User frame accounting");
    ready[1]=old1;ready[2]=old2;
    irq_on();
    wait_ticks(2);
    if(user_kind!=EXITED) {
        print("[FAIL] Leaf did not complete: kind=");dec(user_kind);print(" detail=");dec(user_result);put('\n');
        return 0;
    }
    *result=user_result;
    return 1;
}
