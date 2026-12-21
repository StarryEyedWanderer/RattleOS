static void wait_ticks(uint64_t n);
static int run_candidate(const uint8_t *pkg,size_t len,uint32_t requested_mode,uint32_t quota,
                         unsigned which,uint64_t a,uint64_t b,uint64_t c,uint64_t *result) {
    irq_off();
    struct loader_tx tx={L_IDLE};
    uint32_t before=count_state(USED),free_frames=count_state(FREE);
    uint32_t grant=quota<free_frames?quota:free_frames;
    uint32_t mode=active_mode==1?requested_mode:0;
    uint64_t runs_before=user_runs,maps_before=exec_maps;
    size_t off=which?LEAF_AFTER_OFF:LEAF_STATUS_OFF;
    size_t n=which?LEAF_AFTER_LEN:LEAF_STATUS_LEN;
    if(!loader_kernel_context()||!loader_tables_empty())fail("Loader idle invariant");
    int authorized=loader_ready && result && which<=1 && off<=len && n && n<=4096 &&
                   n<=len-off && gate_decision(pkg,len,mode,grant);
    if(!loader_step(&tx,L_ADMITTED,authorized)) {
        user_denied++;loader_rejected++;
        if(count_state(USED)!=before || user_runs!=runs_before || exec_maps!=maps_before ||
           !loader_tables_empty())fail("Denied loader changed execution state");
        irq_on();
        print("[DENY] No executable mapping: ");
        if(mode!=1)print("strict mode locked");
        else if(grant<2)print("two-frame grant required");
        else print("unrecognized package identity or leaf");
        put('\n');return 0;
    }
    // Only sealed pages in the inactive hierarchy can subsequently be entered.
    uint32_t old1=ready[1],old2=ready[2];ready[1]=ready[2]=0;
    user_tables_init();
    user_kind=LOAD_FAILED;user_result=0;
    if(!user_map_nx(0)||!user_map_nx(USER_PAGES-1))goto rejected;
    if(!loader_mappings(0,before))goto rejected;
    volatile uint8_t *dst=(volatile uint8_t *)page_words(user_phys[0]);
    for(size_t i=0;i<n;i++)dst[i]=pkg[off+i];
    volatile uint64_t *stack=(volatile uint64_t *)page_words(user_phys[USER_PAGES-1]);
    stack[511]=RETURN_SENTINEL;
    // Internal boot-test faults only; all occur in inactive page tables.
    if(loader_fault==1)dst[0]^=1;
    if(loader_fault==2)user_pt[1]=user_pt[0]; // RW+NX alias, never activated
    if(!loader_step(&tx,L_STAGED,loader_mappings(0,before)&&loader_contents(pkg+off,n)))goto rejected;
    if(!loader_step(&tx,L_SEALED,loader_mappings(0,before)&&loader_contents(pkg+off,n)))goto rejected;
    // The proved transition permits this one W->RX change. No writable user alias.
    user_pt[0]=(uint64_t)user_phys[0]*4096|PTE_P|PTE_U;
    if(loader_fault==3)user_pt[0]|=PTE_NX; // seal did not become executable
    if(!loader_step(&tx,L_ENTERED,loader_kernel_context()&&loader_mappings(1,before)&&
            loader_contents(pkg+off,n)&&gate_decision(pkg,len,mode,grant)))goto rejected;
    exec_maps++;user_runs++;user_active=1;user_started=ticks;
    enter_user(USER_BASE,USER_TOP-8,(uintptr_t)user_pml4,a,b,c);
    uint16_t ss;__asm__ volatile("mov %%ss,%0":"=r"(ss));
    if(!loader_step(&tx,L_RETURNED,loader_kernel_context()&&ss==0x10))
        fail("Loader invalid kernel return");
    if(!loader_step(&tx,L_RECLAIMED,loader_reclaim(before)))fail("Loader reclamation");
    ready[1]=old1;ready[2]=old2;
    irq_on();wait_ticks(2);
    if(user_kind!=EXITED) {
        print("[FAIL] Leaf did not complete: kind=");dec(user_kind);print(" detail=");dec(user_result);put('\n');
        return 0;
    }
    if(tx.phase!=L_RECLAIMED)fail("Loader completion phase");
    loader_completed++;
    *result=user_result;return 1;
rejected:
    // Even a partially staged or sealed, never-activated table is discarded.
    tx.phase=UINT32_MAX;
    if(user_runs!=runs_before||exec_maps!=maps_before||!loader_reclaim(before))
        fail("Rejected loader transaction changed execution state");
    user_denied++;loader_rejected++;
    ready[1]=old1;ready[2]=old2;
    irq_on();
    print("[DENY] Loader stage/seal/entry observation rejected; frames reclaimed\n");
    return 0;
}
