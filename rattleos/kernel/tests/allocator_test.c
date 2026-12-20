#define HOST_TEST
#include "allocator.h"
static uint32_t expected(uint32_t p,uint32_t s,uint32_t o) {
    if (p<FIRST||p>=LAST) return 0;
    if (s==0&&o==1) return 1;
    if (s==1&&o==2) return 2;
    return 0;
}
static void wr32(uint8_t *d,uint32_t x) { for(unsigned i=0;i<4;i++) d[i]=(uint8_t)(x>>(8*i)); }
static void wr64(uint8_t *d,uint64_t x) { wr32(d,(uint32_t)x); wr32(d+4,(uint32_t)(x>>32)); }
static void entry(uint8_t *d,uint64_t base,uint64_t len,uint32_t type) {
    wr32(d,20); wr64(d+4,base); wr64(d+12,len); wr32(d+20,type);
}
int main(void) {
    // Exhaustive bounded combinations plus full-width and selected edge values.
    uint32_t values[]={0,1,2,3,4,511,512,4095,4096,UINT32_MAX};
    for(uint32_t p=0;p<=4097;p++)
        for(unsigned s=0;s<10;s++) for(unsigned o=0;o<10;o++)
            if(rattle_transition(p,values[s],values[o])!=expected(p,values[s],values[o])) return 1;
    uint32_t x=0x29485923u;
    for(unsigned i=0;i<100000;i++) {
        x=x*1664525u+1013904223u; uint32_t p=x;
        x=x*1664525u+1013904223u; uint32_t s=x;
        x=x*1664525u+1013904223u; uint32_t o=x;
        if(rattle_transition(p,s,o)!=expected(p,s,o)) return 2;
        if(rattle_transition(p&8191,s&7,o&7)!=expected(p&8191,s&7,o&7)) return 3;
    }
    uint8_t m[120];
    // Reserved records intentionally precede the usable record.
    entry(m,600ull*4096+1,1,2);
    entry(m+24,1000ull*4096,8192,3);
    entry(m+48,0x100000000ull,4096,1);
    entry(m+72,1100ull*4096+1,0,2);
    entry(m+96,0x200000,0xe00000,1);
    if(!init_map(m,sizeof m) || count_state(FREE)!=LAST-FIRST-3) return 4;
    if(states[600]!=UNAVAILABLE||states[1000]!=UNAVAILABLE||states[1001]!=UNAVAILABLE||states[1100]!=FREE) return 5;
    if(change_page(600,ALLOC)||change_page(1001,ALLOC)||free_page(600)||change_page(511,ALLOC)) return 6;
    if(!allocator_test()) return 7;
    uint32_t p=alloc_page();
    if(p!=512||!allocated(p)||!free_page(p)||free_page(p)) return 8;
    if(init_map(m,sizeof m-1)||count_state(FREE)!=0||alloc_page()!=0) return 9;
    entry(m,UINT64_MAX-15,32,1);
    if(init_map(m,sizeof m)||count_state(FREE)!=0) return 10;
    entry(m,0x200001,8190,1);
    if(!init_map(m,24)||count_state(FREE)!=0) return 11;
    entry(m,0x200001,8191,1);
    if(!init_map(m,24)||count_state(FREE)!=1||alloc_page()!=513||alloc_page()!=0||!free_page(513)) return 12;
    wr32(m,19);
    if(init_map(m,24)||count_state(FREE)!=0) return 13;
    entry(m,0x200000,0xe00000,1);
    if(!init_map(m,24)||count_state(FREE)!=3584||!allocator_test()) return 14;
    return 0;
}
