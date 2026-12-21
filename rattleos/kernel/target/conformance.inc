static const uint8_t *rfx_image(unsigned which) {return which?rfx_code_b:rfx_code_a;}

static int rfx_boot_test(void) {
    if(active_mode!=1) {print("[PASS] Strict mode denies RFX execution\n");return 1;}
    if(!rfx_exact(rfx_code_a,RFX_BYTES,0)||!rfx_exact(rfx_code_b,RFX_BYTES,1))return 0;
    rfx_ready=1;
    uint32_t used=count_state(USED);
    uint64_t runs=user_runs,maps=exec_maps,completed=rfx_completed,denied=user_denied;
    uint8_t bad[RFX_BYTES];
    for(unsigned i=0;i<RFX_BYTES;i++)bad[i]=rfx_code_b[i];
    bad[18]^=1;
    struct rfx_grant g=rfx_minimum;
    uint64_t v=0x4321;
    // Every insufficient grant or identity must be refused before mapping.
    if(run_rfx(rfx_code_a,RFX_BYTES,0,2,0,g,100,20,30,&v))return 0;
    if(run_rfx(rfx_code_a,RFX_BYTES,1,1,0,g,100,20,30,&v))return 0;
    if(run_rfx(rfx_code_a,RFX_BYTES-1,1,2,0,g,100,20,30,&v))return 0;
    if(run_rfx(bad,RFX_BYTES,1,2,1,g,100,20,30,&v))return 0;
    if(run_rfx(rfx_code_a,RFX_BYTES,1,2,1,g,100,20,30,&v))return 0;
    if(run_rfx(rfx_code_a,RFX_BYTES,1,2,2,g,100,20,30,&v))return 0;
    g.stack=15;if(run_rfx(rfx_code_a,RFX_BYTES,1,2,0,g,100,20,30,&v))return 0;
    g=rfx_minimum;g.fuel=20;if(run_rfx(rfx_code_a,RFX_BYTES,1,2,0,g,100,20,30,&v))return 0;
    g=rfx_minimum;g.reads=3;if(run_rfx(rfx_code_a,RFX_BYTES,1,2,0,g,100,20,30,&v))return 0;
    g=rfx_minimum;g.writes=2;if(run_rfx(rfx_code_a,RFX_BYTES,1,2,0,g,100,20,30,&v))return 0;
    g=rfx_minimum;g.heap=1;if(run_rfx(rfx_code_b,RFX_BYTES,1,2,1,g,100,20,30,&v))return 0;
    if(v!=0x4321||user_runs!=runs||exec_maps!=maps||rfx_completed!=completed||
       user_denied!=denied+11||count_state(USED)!=used||!loader_tables_empty())return 0;
    print("[PASS] RFX: 11 identity/stack/fuel/read/write/heap/frame denials before execution\n");
    for(uint32_t fault=1;fault<=3;fault++) {
        loader_fault=fault;
        int ok=run_rfx(rfx_code_b,RFX_BYTES,1,2,1,rfx_minimum,100,20,30,&v);
        loader_fault=0;
        if(ok||v!=0x4321||user_runs!=runs||exec_maps!=maps||count_state(USED)!=used||!loader_tables_empty())return 0;
    }
    if(user_denied!=denied+14)return 0;
    print("[PASS] RFX: corrupt staging, alias and failed seal rolled back\n");
    static const uint64_t cases[][3]={
        {100,20,30},{100,20,81},{100,101,1},{0,0,0},{0,1,UINT64_MAX},
        {UINT64_MAX,0,UINT64_MAX},{UINT64_MAX,UINT64_MAX-1,2},
        {UINT64_MAX,UINT64_MAX,UINT64_MAX},{1ull<<63,0,(1ull<<63)+1},
        {1ull<<63,(1ull<<63)-1,1}
    };
    uint64_t faults=user_faults,timeouts=user_timeouts,phases=loader_completed;
    for(unsigned which=0;which<2;which++)for(unsigned i=0;i<sizeof cases/sizeof cases[0];i++) {
        const uint64_t *c=cases[i];
        if(!run_rfx(rfx_image(which),RFX_BYTES,1,2,which,rfx_minimum,c[0],c[1],c[2],&v)||
            v!=rfx_result(c[0],c[1],c[2])||count_state(USED)!=used||!loader_tables_empty())return 0;
    }
    if(user_runs!=runs+20||exec_maps!=maps+20||loader_completed!=phases+20||
       rfx_completed!=completed+20||user_faults!=faults||user_timeouts!=timeouts)return 0;
    print("[PASS] 20 gated multi-function RFX calls, two distinct rel32 layouts, exact R15 floor, return and reclamation\n");
    return 1;
}
static void rfx_info(void) {
    print("RFX-2 bounded / bounded2 | exact 83-byte direct-object images | development-only\n");
    print("ABI: 2 frames, 16 extra stack bytes, 21 instructions, 4 reads, 3 writes, zero heap\n");
    print("Completed RFX calls: ");dec(rfx_completed);put('\n');
}
