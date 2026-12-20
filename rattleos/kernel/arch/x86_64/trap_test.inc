static int trap_test(void) {
    uint32_t prev=traps;
    __asm__ volatile("int3":::"memory");
    return traps==prev+1;
}
