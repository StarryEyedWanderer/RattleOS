static void s22_value(uint64_t v) {
    if(v>=UINT64_MAX-5){put('-');dec(UINT64_MAX-v+1);}else dec(v);
}
static void s22_stats(void) {
    print("SYS22 runs=");dec(s22_completed);print(" attempts=");dec(s22_attempts);
    print(" charged=");dec(s22_charged);print(" console bytes=");dec(s22_emitted);
    print(" errors=");dec(s22_denied);print(" I/O errors=");dec(s22_iofail);
    print(" incomplete=");dec(s22_incomplete);print(" active=");dec(s22_active);
    print(" live credits=");dec(s22_current.left);put('\n');
}
static int s22_boot_test(void) {
    if(active_mode!=1){print("[PASS] Strict mode denies SYS22\n");return 1;}
    if(!s22_exact(sys22_shim,S22_BYTES))return 0;
    s22_ready=1;
    uint64_t result=0x1234,denied=user_denied,runs=user_runs,maps=exec_maps;
    uint32_t used=count_state(USED);
    uint8_t bad[S22_BYTES];for(unsigned i=0;i<S22_BYTES;i++)bad[i]=sys22_shim[i];bad[13]^=1;
    struct s22_grant g={1,2};
    if(run_sys22(sys22_shim,S22_BYTES,0,2,g,1,0,0,&result)||
       run_sys22(sys22_shim,S22_BYTES,1,1,g,1,0,0,&result)||
       run_sys22(bad,S22_BYTES,1,2,g,1,0,0,&result)||
       run_sys22(sys22_shim,S22_BYTES-1,1,2,g,1,0,0,&result)||
       run_sys22(sys22_shim,S22_BYTES,1,2,(struct s22_grant){0,2},1,0,0,&result)||
       run_sys22(sys22_shim,S22_BYTES,1,2,(struct s22_grant){1,0},1,0,0,&result)||
       run_sys22(sys22_shim,S22_BYTES,1,2,(struct s22_grant){2,3},1,0,0,&result))return 0;
    if(result!=0x1234||user_denied!=denied+7||user_runs!=runs||exec_maps!=maps||
       count_state(USED)!=used||!loader_tables_empty()||s22_active||s22_current.left)return 0;
    print("[PASS] SYS22 seven strict/identity/frame/capability/credit denials before mapping\n");
    uint64_t first=s22_attempts,charged=s22_charged,emitted=s22_emitted,errors=s22_denied,
             faults=user_faults,timeouts=user_timeouts,completed=s22_completed,iofail=s22_iofail;
    static const struct {uint32_t cap,credits;uint64_t nr,a,b,first,last;uint32_t emitted,denied;} cases[]={
        {1,2,1,0,0,65536,65536,0,0},
        {1,2,3,0,0,1,0,0,0},
        {1,2,0x100000001ull,0,0,S22_ENOSYS,S22_ENOSYS,0,2},
        {2,2,2,65,1,S22_EINVAL,S22_EINVAL,0,2},
        {1,2,2,65,0,S22_ECAP,S22_ECAP,0,2},
        {2,2,2,65,0,1,1,2,0},
        {2,1,2,66,0,1,S22_EBUDGET,1,1},
        {1,1,1,0,0,65536,S22_EBUDGET,0,1}
    };
    print("[BOOT] SYS22 real ring-3 SYSCALL/IRET tests; expected console bytes: AAB\n");
    for(unsigned i=0;i<sizeof cases/sizeof cases[0];i++) {
        g=(struct s22_grant){cases[i].cap,cases[i].credits};
        if(!run_sys22(sys22_shim,S22_BYTES,1,2,g,cases[i].nr,cases[i].a,cases[i].b,&result)||
           !s22_last_ok||result!=cases[i].last||s22_last.first!=cases[i].first||s22_last.last!=cases[i].last||
           s22_last.emitted!=cases[i].emitted||s22_last.denied!=cases[i].denied||s22_last.left||
           s22_last.charged!=g.credits||count_state(USED)!=used||!loader_tables_empty()||s22_active||s22_current.left)return 0;
    }
    put('\n');
    if(s22_completed!=completed+8||s22_attempts!=first+16||s22_charged!=charged+14||s22_emitted!=emitted+3||
       s22_denied!=errors+8||s22_iofail!=iofail||user_faults!=faults||user_timeouts!=timeouts||user_runs!=runs+8||exec_maps!=maps+8)return 0;
    print("[PASS] SYS22 16 real syscalls: exact responses, charged denials, console capability, exhausted credits, return and frame reclamation\n");
    return 1;
}
static int s22_shell(unsigned n,char **a) {
    if(n==1&&eq(a[0],"sysstats")){s22_stats();return 1;}
    if(n==1&&eq(a[0],"systest")){if(!s22_boot_test())fail("SYS22 conformance");return 1;}
    if(!eq(a[0],"syscall"))return 0;
    uint64_t nr,arg,result;uint32_t cap,credits;
    if(n!=5||!number64(a[1],&nr)||!number64(a[2],&arg)||!number(a[3],&cap)||!number(a[4],&credits)) {
        print("[DENY] syscall NR ARG CAP CREDITS (unsigned decimal)\n");return 1;
    }
    if(run_sys22(sys22_shim,S22_BYTES,1,2,(struct s22_grant){cap,credits},nr,arg,0,&result)) {
        put('\n');print("[RETURN] first=");s22_value(s22_last.first);print(" second=");s22_value(result);
        print(" charged=");dec(s22_last.charged);print(" bytes=");dec(s22_last.emitted);put('\n');
    }
    return 1;
}
