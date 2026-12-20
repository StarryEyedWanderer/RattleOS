static int eq(const char *a,const char *b) {
    while (*a && *a==*b) { a++; b++; }
    return *a==*b;
}
static int number(const char *s,uint32_t *v) {
    uint32_t n=0;
    if (!*s) return 0;
    while (*s) {
        if (*s<'0'||*s>'9') return 0;
        uint32_t d=(uint32_t)(*s++-'0');
        if(n>(UINT32_MAX-d)/10) return 0;
        n=n*10+d;
    }
    *v=n; return 1;
}
static int number64(const char *s,uint64_t *out) {
    if(!*s)return 0;
    uint64_t v=0;
    while(*s) {
        if(*s<'0'||*s>'9')return 0;
        unsigned d=(unsigned)(*s++-'0');
        if(v>(UINT64_MAX-d)/10)return 0;
        v=v*10+d;
    }
    *out=v;return 1;
}
static unsigned split(char *s,char **a) {
    unsigned n=0;
    while (*s) {
        while (*s==' '||*s=='\t') s++;
        if (!*s) break;
        if (n==5) return 6;
        a[n++]=s;
        while (*s && *s!=' ' && *s!='\t') s++;
        if (*s) *s++=0;
    }
    return n;
}
static void help(void) {
    print("help          Show commands\n"
          "mem           Physical page counts\n"
          "alloc         Reserve one zeroed 4 KiB page\n"
          "free PAGE     Release and scrub an allocated page\n"
          "write PAGE N  Write a decimal u32 into its first word\n"
          "read PAGE     Read its first word\n"
          "pages         List allocated page IDs (first 64)\n"
          "test          Exercise allocator (requires empty pool)\n"
          "start ID      Resume worker 1 or 2\n"
          "stop ID       Pause worker 1 or 2\n"
          "jobs          Task counters and driver statistics\n"
          "ticks         Hardware timer tick count (~100/s)\n"
          "sleep MS      Wait 1-10000 ms (timer driven)\n"
          "schedtest     Test preemption, pause and resume\n"
          "packages      Show exact admitted development reference\n"
          "run charge LIMIT USED UNITS   Run two checked leaves in ring 3\n"
          "run hello     Demonstrate ordinary ELF denial\n"
          "run forged    Demonstrate rehashed tamper denial\n"
          "run truncated Demonstrate missing bytes denial\n"
          "run lowgrant  Demonstrate insufficient grant denial\n"
          "gatetest      Retest gate and checked leaf calls\n"
          "strict        One-way lock: deny ALL userspace execution\n"
          "userstats     Gate, mappings and ring-3 entries\n"
          "trap          Trigger and recover from INT3\n"
          "fault         Trigger fatal invalid-opcode exception (exits VM)\n"
          "poweroff      Exit QEMU\n");
}
