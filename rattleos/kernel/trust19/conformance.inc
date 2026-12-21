static int trust19_test_wp(uintptr_t addr,uint64_t flags) {
    if(!loader_kernel_context()||addr<0x100000||addr>=0x200000||
       (trust19_expected(addr/4096)&~MEM17_ADDR_MASK)!=flags)return 0;
    uint8_t value=*(volatile uint8_t *)addr;
    uint32_t old=mem17_wp_faults;
    mem17_probe_address=addr;mem17_probe_pending=1;
    mem17_probe_write(addr,value);
    if(mem17_probe_pending){mem17_probe_pending=0;return 0;}
    if(mem17_wp_faults!=old+1||*(volatile uint8_t *)addr!=value)return 0;
    trust19_wp_faults++;
    return 1;
}
static int trust19_test_locked(void) {
    // Caller must be in inactive kernel CR3, interrupts disabled.
    if(!mem17_check_identity()||!loader_tables_empty()||
       !trust19_test_wp((uintptr_t)mem17_fault_resume,PTE_P)||
       !trust19_test_wp((uintptr_t)trust19_ro_probe,PTE_P|PTE_NX))return 0;
    uintptr_t addr=(uintptr_t)trust19_nx_target;
    if(addr<0x100000||addr>=0x200000||
       (trust19_expected(addr/4096)&~MEM17_ADDR_MASK)!=(PTE_P|PTE_W|PTE_NX)||
       trust19_nx_target[0]!=0x0f||trust19_nx_target[1]!=0x0b)return 0;
    uint32_t old=trust19_nx_faults;
    trust19_nx_pending=1;
    trust19_probe_nx(addr);
    if(trust19_nx_pending){trust19_nx_pending=0;return 0;}
    if(trust19_nx_faults!=old+1||!mem17_check_identity())return 0;
    print("[PASS] Kernel text RX, rodata RO+NX, data RW+NX; unused bootstrap aliases removed\n");
    print("[PASS] Actual kernel text/rodata WP faults and data NX fetch fault recovered exactly\n");
    return 1;
}
static void trust19_stats(void) {
    irq_off();
    int ok=mem17_check_identity();
    uint32_t text=(uintptr_t)__kernel_text_end/4096-256,
             ro=((uintptr_t)__kernel_ro_end-(uintptr_t)__kernel_text_end)/4096,
             data=((uintptr_t)__kernel_end-(uintptr_t)__kernel_ro_end)/4096;
    uint32_t wp=trust19_wp_faults,nx=trust19_nx_faults;
    irq_on();
    if(!ok)fail("Kernel protection audit");
    print("Kernel image pages: RX=");dec(text);print(" RO+NX=");dec(ro);print(" RW+NX=");dec(data);put('\n');
    print("Bootstrap aliases absent | kernel WP probes=");dec(wp);print(" data NX probes=");dec(nx);put('\n');
}
