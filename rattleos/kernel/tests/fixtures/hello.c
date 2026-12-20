#include <stdint.h>
#include <stddef.h>
static volatile uint32_t bss_word;
static volatile uint32_t data_word=0x12345678u;
static long sys3(long n,long a,long b,long c) {
    long r;
    __asm__ volatile("syscall":"=a"(r):"a"(n),"D"(a),"S"(b),"d"(c):"rcx","r11","memory");
    return r;
}
static int message(const char *p,size_t n) {return sys3(1,1,(long)p,(long)n)==(long)n;}
#define SAY(s) message(s,sizeof(s)-1)
int hello_main(const uintptr_t *initial_stack) {
    if(initial_stack[0]!=1 || !initial_stack[1] || !*(const char *)initial_stack[1] || initial_stack[2]!=0) return 1;
    if(bss_word!=0 || data_word!=0x12345678u) return 2;
    bss_word=0xABCDEFu; data_word=7;
    if(bss_word!=0xABCDEFu || data_word!=7) return 3;
    if(!SAY("Hello from an ordinary statically linked Linux ELF!\r\n")) return 4;
    if(sys3(39,0,0,0)<=0) return 5;  // getpid
    if(sys3(1,1,0,1)!=-14) return 6; // EFAULT
    if(sys3(1,1,0x40100000,1)!=-14) return 7; // in window but unmapped
    if(sys3(1,9,(long)"x",1)!=-9) return 8; // EBADF
    if(sys3(0x7fffffff,0,0,0)!=-38) return 9; // ENOSYS
    if(!SAY("[user] initial stack, BSS, data, getpid and syscall errors OK\r\n")) return 10;
    return 42;
}
