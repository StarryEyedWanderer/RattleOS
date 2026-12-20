static size_t package_size(void) {return ((size_t)((uintptr_t)rpk_end-(uintptr_t)rpk_start));}
static void prepare_forgery(void) {
    if(package_size()!=RPK_SIZE)fail("Embedded package size");
    for(size_t i=0;i<RPK_SIZE;i++)forged_package[i]=rpk_start[i];
    forged_package[FORGE_BYTE_OFF]^=1;
    for(unsigned i=0;i<64;i++)forged_package[FORGE_DIGEST_OFF+i]=forged_digest[i];
}
static int deny_tests(void) {
    uint64_t v=0x4321,runs=user_runs,maps=exec_maps;
    uint32_t used=count_state(USED);
    if(run_candidate(rpk_start,package_size(),0,2,0,0,0,0,&v))return 0;
    if(run_candidate(raw_elf_start,((size_t)((uintptr_t)raw_elf_end-(uintptr_t)raw_elf_start)),1,2,0,0,0,0,&v))return 0;
    if(run_candidate(rpk_start,package_size()-1,1,2,0,0,0,0,&v))return 0;
    if(run_candidate(forged_package,RPK_SIZE,1,2,0,0,0,0,&v))return 0;
    if(run_candidate(rpk_start,package_size(),1,1,0,0,0,0,&v))return 0;
    if(v!=0x4321||runs!=user_runs||maps!=exec_maps||used!=count_state(USED))return 0;
    print("[PASS] Strict, raw ELF, truncated, rehashed forgery, and inadequate grant denied before executable mapping\n");
    return 1;
}
static int charge(uint64_t limit,uint64_t used,uint64_t units,uint64_t *status,uint64_t *after) {
    if(!run_candidate(rpk_start,package_size(),1,2,0,limit,used,units,status))return 0;
    return run_candidate(rpk_start,package_size(),1,2,1,limit,used,units,after);
}
static int gate_test(void) {
    if(!deny_tests())return 0;
    if(active_mode!=1) {print("[PASS] Strict locked: no execution permitted\n");return 1;}
    static const uint64_t cases[][5]={
        {100,20,30,0,50},{100,20,80,0,100},{100,20,81,3,20},
        {100,20,0,1,20},{100,101,0,7,101},
        {UINT64_MAX,UINT64_MAX-1,2,3,UINT64_MAX-1},
        {UINT64_MAX,UINT64_MAX-1,1,0,UINT64_MAX}
    };
    for(unsigned i=0;i<sizeof cases/sizeof cases[0];i++) {
        uint64_t s,v;
        if(!charge(cases[i][0],cases[i][1],cases[i][2],&s,&v)||
           s!=cases[i][3]||v!=cases[i][4])return 0;
    }
    print("[PASS] 14 gated ring-3 leaf calls; successful returns, bounds, overflow, W^X, and frame reclamation\n");
    return 1;
}
