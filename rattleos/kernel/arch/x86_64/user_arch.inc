static uint64_t rdmsr64(uint32_t msr) {
    uint32_t lo,hi; __asm__ volatile("rdmsr":"=a"(lo),"=d"(hi):"c"(msr));
    return ((uint64_t)hi<<32)|lo;
}
static void wrmsr64(uint32_t msr,uint64_t v) {
    __asm__ volatile("wrmsr"::"c"(msr),"a"((uint32_t)v),"d"((uint32_t)(v>>32)):"memory");
}
static void cpuid(uint32_t leaf,uint32_t *a,uint32_t *d) {
    uint32_t b,c; __asm__ volatile("cpuid":"=a"(*a),"=b"(b),"=c"(c),"=d"(*d):"a"(leaf),"c"(0));
    (void)b;(void)c;
}
static int user_arch_init(void) {
    uint32_t a,d;
    cpuid(0x80000000,&a,&d); if(a<0x80000001) return 0;
    cpuid(0x80000001,&a,&d); if((d&((1u<<20)|(1u<<11)))!=((1u<<20)|(1u<<11))) return 0;
    __asm__ volatile("mov %%cr3,%0":"=r"(kernel_cr3));
    tss.rsp[0]=(uintptr_t)user_kernel_stack_top;
    tss.iomap=sizeof(tss); // beyond descriptor limit: deny all ring-3 I/O
    uint64_t base=(uintptr_t)&tss,lim=sizeof(tss)-1;
    gdt[5]=(lim&0xffff)|((base&0xffffff)<<16)|(0x89ull<<40)|((lim&0xf0000)<<32)|((base&0xff000000)<<32);
    gdt[6]=base>>32;
    __asm__ volatile("ltr %0"::"r"((uint16_t)0x28):"memory");
    wrmsr64(0xc0000080,rdmsr64(0xc0000080)|1ull|(1ull<<11)); // SCE, NXE
    wrmsr64(0xc0000081,(0x10ull<<48)|(0x08ull<<32)); // STAR
    wrmsr64(0xc0000082,(uintptr_t)syscall_entry); // LSTAR
    wrmsr64(0xc0000084,(1ull<<8)|(1ull<<9)|(1ull<<10)|(3ull<<12)|(1ull<<14)|(1ull<<18)); // SFMASK
    uint64_t cr0; __asm__ volatile("mov %%cr0,%0":"=r"(cr0));
    cr0|=(1ull<<16)|(1ull<<3); // WP, TS (no FP/SIMD state support yet)
    __asm__ volatile("mov %0,%%cr0"::"r"(cr0):"memory");
    return 1;
}
