static void mem17_stats(void) {
    uint32_t n[4]={0};
    irq_off();
    for(uint32_t p=FIRST;p<LAST;p++){
        if(mem17_roles[p]>3)fail("Invalid memory role");
        n[mem17_roles[p]]++;
    }
    int intact=mem17_check_identity();
    irq_on();
    if(!intact)fail("Memory identity audit");
    print("Pool: 3584 split 4KiB mappings, supervisor NX | sealed code supervisor RO\n");
    print("Loader roles: staging=");dec(n[1]);print(" sealed=");dec(n[2]);
    print(" stack=");dec(n[3]);print(" | WP probe faults=");dec(mem17_wp_faults);put('\n');
}
static int mem17_boot_test(void) {
    irq_off();
    if(!loader_tables_empty()||!mem17_check_identity())return 0;
    uint32_t baseline=count_state(USED),admin=alloc_page();
    if(!admin)return 0;
    page_words(admin)[0]=0x4d313721u;
    uint32_t before=count_state(USED);
    user_tables_init();
    if(!user_map_nx(0)||!user_map_nx(USER_PAGES-1)||!loader_mappings(0,before))return 0;
    uint32_t code=user_phys[0],stack=user_phys[USER_PAGES-1];
    if(user_map_nx(0)||user_map_nx(1)||free_page(code)||free_page(stack)||
       mem17_step(code,3,M17_SEALED)||rattle_mem_pair_ok(code,code))return 0;
    user_pt[1]=user_pt[0];
    if(loader_mappings(0,before))return 0;
    user_pt[1]=0;
    page_words(code)[0]=0x11223344u;page_words(stack)[0]=0x55667788u;
    if(!mem17_seal_code()||!loader_mappings(1,before)||!mem17_test_write(code))return 0;
    if(free_page(code)||mem17_step(code,4,M17_NONE)||mem17_step(code,5,M17_STAGE))return 0;
    user_pt[0]|=PTE_W;
    if(loader_mappings(1,before))return 0;
    user_pt[0]&=~PTE_W;
    user_pt[USER_PAGES-1]&=~PTE_NX;
    if(loader_mappings(1,before))return 0;
    user_pt[USER_PAGES-1]|=PTE_NX;
    user_pdpt[0]|=PTE_U;
    if(loader_mappings(1,before))return 0;
    user_pdpt[0]&=~PTE_U;
    uint64_t old=user_pt[USER_PAGES-1];
    user_pt[USER_PAGES-1]=mem17_pte(admin,M17_STACK,2);
    if(loader_mappings(1,before))return 0;
    user_pt[USER_PAGES-1]=old;
    if(!loader_mappings(1,before)||!loader_reclaim(before)||
       !allocated(admin)||page_words(admin)[0]!=0x4d313721u||
       !free_page(admin)||count_state(USED)!=baseline)return 0;
    irq_on();
    print("[PASS] 3584 supervisor 4KiB aliases: NX throughout, sealed code read-only\n");
    print("[PASS] Ownership denied duplicate, mapped release, alias and foreign frame; W^X and U/S checks\n");
    print("[PASS] Actual supervisor WP page fault at sealed code alias; exact recovery\n");
    print("[PASS] User mappings destroyed before unseal, scrub and free; unrelated frame preserved\n");
    return 1;
}
