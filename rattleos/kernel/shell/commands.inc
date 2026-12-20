static void command(char *line) {
    char *a[5]; unsigned n=split(line,a); uint32_t p,v;
    if (!n) return;
    if (n==1 && eq(a[0],"help")) help();
    else if (n==1 && eq(a[0],"mem")) mem();
    else if (n==1 && eq(a[0],"alloc")) {
        p=alloc_page(); if (!p) print("[DENY] Out of usable pages\n");
        else { print("[ALLOC] "); describe(p); put('\n'); }
    } else if (n==2 && eq(a[0],"free") && number(a[1],&p)) {
        if (!free_page(p)) print("[DENY] Not an allocated page\n");
        else { print("[FREE] "); describe(p); put('\n'); }
    } else if (n==2 && eq(a[0],"read") && number(a[1],&p)) {
        if (!allocated(p)) print("[DENY] Not an allocated page\n");
        else { print("value="); dec(page_words(p)[0]); put('\n'); }
    } else if (n==3 && eq(a[0],"write") && number(a[1],&p) && number(a[2],&v)) {
        if (!allocated(p)) print("[DENY] Not an allocated page\n");
        else { page_words(p)[0]=v; print("[OK] Wrote first word\n"); }
    } else if (n==1 && eq(a[0],"pages")) {
        unsigned shown=0;
        for (p=FIRST;p<LAST && shown<64;p++) if(allocated(p)) { describe(p); put('\n'); shown++; }
        print("Allocated total: "); dec(count_state(USED)); put('\n');
    } else if (n==1 && eq(a[0],"test")) {
        if (count_state(USED)) print("[DENY] Free all pages first\n");
        else if (!allocator_test()) fail("Allocator self-test");
        else print("[PASS] Allocator exhaustion, reuse, scrubbing and denial\n");
    } else if (n==2 && (eq(a[0],"start")||eq(a[0],"stop")) && number(a[1],&p)) {
        if(p<1 || p>=TASKS) print("[DENY] Worker ID must be 1 or 2\n");
        else { irq_off(); ready[p]=eq(a[0],"start"); irq_on();
               print(eq(a[0],"start")?"[START] Worker ":"[STOP] Worker "); dec(p); put('\n'); }
    } else if(n==1 && eq(a[0],"jobs")) jobs();
    else if(n==1 && eq(a[0],"ticks")) { print("Timer ticks: "); dec(ticks); put('\n'); }
    else if(n==2 && eq(a[0],"sleep") && number(a[1],&v)) {
        if(!v || v>10000) print("[DENY] 1-10000 milliseconds\n");
        else { wait_ticks((v+9)/10); print("[OK] Timer wait complete\n"); }
    } else if(n==1 && eq(a[0],"schedtest")) {
        if(!scheduler_test()) fail("Preemptive scheduling test");
        print("[PASS] Both workers preempted; pause/resume verified\n");
    } else if(n==1 && eq(a[0],"packages")) {
        print("resource-reference.rpk | development-only | SHA-256 ");print(RPK_ID);put('\n');
        print("Allowed code: exact charge_status and charge_after leaves; 2 frames per invocation\n");
    } else if(n==5 && eq(a[0],"run") && eq(a[1],"charge")) {
        uint64_t limit,used,units,status,after;
        if(!number64(a[2],&limit)||!number64(a[3],&used)||!number64(a[4],&units))
            print("[DENY] Use unsigned 64-bit decimal inputs\n");
        else if(charge(limit,used,units,&status,&after)) {
            print("[RETURN] status=");dec(status);print(" after=");dec(after);put('\n');
            print("[PASS] Both exact leaves completed; frames reclaimed\n");
        }
    } else if(n==2 && eq(a[0],"run")) {
        uint64_t v;
        if(eq(a[1],"hello"))run_candidate(raw_elf_start,((size_t)((uintptr_t)raw_elf_end-(uintptr_t)raw_elf_start)),1,2,0,0,0,0,&v);
        else if(eq(a[1],"forged"))run_candidate(forged_package,RPK_SIZE,1,2,0,0,0,0,&v);
        else if(eq(a[1],"truncated"))run_candidate(rpk_start,package_size()-1,1,2,0,0,0,0,&v);
        else if(eq(a[1],"lowgrant"))run_candidate(rpk_start,package_size(),1,1,0,0,0,0,&v);
        else print("[DENY] No matching admitted profile; try run charge LIMIT USED UNITS\n");
    } else if(n==1 && eq(a[0],"gatetest")) {
        if(!gate_test())fail("Admission gate self-test");
    } else if(n==1 && eq(a[0],"strict")) {
        active_mode=0;
        print("[LOCKED] Strict admission mode: no current package has complete machine evidence. No unlock in this boot.\n");
    } else if(n==1 && eq(a[0],"userstats")) user_stats();
    else if (n==1 && eq(a[0],"trap")) {
        if (!trap_test()) fail("INT3 recovery");
        print("[PASS] Breakpoint handled; execution resumed\n");
    } else if (n==1 && eq(a[0],"fault")) {
        print("Triggering deliberate UD2; expect kernel panic and VM exit.\n");
        expect_fault=1;
        __asm__ volatile("ud2":::"memory");
        fail("UD2 unexpectedly returned");
    } else if (n==1 && (eq(a[0],"poweroff")||eq(a[0],"exit"))) {
        print("RattleOS shutdown.\n"); stop(0x10);
    } else print("Invalid command. Type help.\n");
}
static void shell(void) {
    char line[96]; unsigned n=0; int overflow=0, previous_cr=0;
    print("rattleos# ");
    for (;;) {
        int c=getch();
        if(c<0) { overflow=1; continue; }
        if (c=='\n' && previous_cr) { previous_cr=0; continue; }
        previous_cr=(c=='\r');
        if (c=='\r'||c=='\n') {
            put('\n'); line[n]=0;
            if (overflow) print("Command too long.\n"); else command(line);
            n=0; overflow=0; print("rattleos# ");
        } else if (c==8||c==127) {
            if (n && !overflow) { n--; print("\b \b"); }
        } else if (c>=32 && c<=126) {
            if (!overflow && n<sizeof(line)-1) { line[n++]=c; put(c); }
            else overflow=1;
        }
    }
}
