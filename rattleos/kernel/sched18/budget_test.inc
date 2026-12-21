// Real PIC IRQ0 pending observation used only to test a one-tick grant.
// No interrupt is synthesized and no unproved user payload is introduced.
static int irq18_prepare_user_budget(void) {
    if(!loader_kernel_context()||irq18_user_left)return 0;
    if(irq18_test_pending){
        out8(0x20,0x0a); // select PIC IRR
        unsigned n;
        for(n=0;n<2000000;n++)if(in8(0x20)&1)break;
        if(n==2000000)return 0;
        irq18_user_left=1;
    }else irq18_user_left=USER_BUDGET;
    return 1;
}
