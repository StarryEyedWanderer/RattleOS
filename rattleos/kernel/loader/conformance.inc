static int loader_boot_test(void) {
    irq_off();
    if(!loader_kernel_context() || !loader_tables_empty() || !exact_package(rpk_start,package_size())) {
        irq_on();return 0;
    }
    // Test the real machine leaf for every small-domain transition, plus extremes.
    for(uint32_t p=0;p<16;p++)for(uint32_t e=0;e<16;e++)for(uint32_t v=0;v<16;v++) {
        uint32_t want=v==1&&p<6&&e==p+1?e:0;
        if(rattle_loader_advance(p,e,v)!=want){irq_on();return 0;}
    }
    if(rattle_loader_advance(UINT32_MAX,0,1)||rattle_loader_advance(3,4,UINT32_MAX)) {
        irq_on();return 0;
    }
    struct loader_tx tx={L_IDLE};
    if(loader_step(&tx,L_ENTERED,1)||loader_step(&tx,L_ADMITTED,1)) {
        irq_on();return 0;
    }
    loader_ready=1;irq_on();
    print("[PASS] Boot CPU/CR3/WP/NX and package identity observations; proved loader phases\n");
    uint64_t runs=user_runs,maps=exec_maps,denied=loader_rejected;
    uint32_t used=count_state(USED);
    for(uint32_t fault=1;fault<=3;fault++) {
        uint64_t v=0x1234;
        loader_fault=fault;
        int admitted=run_candidate(rpk_start,package_size(),1,2,0,100,20,30,&v);
        loader_fault=0;
        if(admitted||v!=0x1234||user_runs!=runs||exec_maps!=maps||count_state(USED)!=used||
           !loader_tables_empty())return 0;
    }
    if(loader_rejected!=denied+3)return 0;
    print("[PASS] Wrong copied bytes, NX alias and failed seal denied before user entry; rollback complete\n");
    return 1;
}
