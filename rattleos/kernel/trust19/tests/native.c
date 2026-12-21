#define HOST_TEST
#include "allocator19.h"
#include "trust19/map_test.inc"
extern uint64_t rattle_boot_kernel_flags(uint32_t,uint32_t,uint32_t,uint32_t);
static uint64_t want_flags(uint32_t p,uint32_t t,uint32_t r,uint32_t d) {
    if(t<=256||r<t||d<r||d>512||p<256||p>=d)return 0;
    return p<t?1:p<r?0x8000000000000001ull:0x8000000000000003ull;
}
static uint32_t want_span(uint32_t a,uint32_t n) {
    return a>=4096&&n&&n<=65536&&(uint64_t)a+n<=2097152;
}
static uint32_t want_next(uint32_t p,uint32_t n,uint32_t s) {
    uint64_t v=(uint64_t)p+4+s;
    return n<=65536&&s>=20&&v<=n?(uint32_t)v:0;
}
int main(void) {
    const uint32_t v[]={0,255,256,257,259,300,400,511,512,513,UINT32_MAX};
    for(unsigned t=0;t<11;t++)for(unsigned r=0;r<11;r++)for(unsigned d=0;d<11;d++){
        for(uint32_t p=0;p<=512;p++)
            if(rattle_boot_kernel_flags(p,v[t],v[r],v[d])!=want_flags(p,v[t],v[r],v[d]))return 1;
        if(rattle_boot_kernel_flags(UINT32_MAX,v[t],v[r],v[d]))return 2;
    }
    const uint32_t lens[]={0,1,52,65536,65537,UINT32_MAX};
    for(uint32_t a=0;a<=2097153;a++)for(unsigned j=0;j<6;j++)
        if(rattle_boot_boot_span(a,lens[j])!=want_span(a,lens[j]))return 3;
    for(unsigned j=0;j<6;j++)if(rattle_boot_boot_span(UINT32_MAX,lens[j]))return 4;
    for(uint32_t p=0;p<=128;p++)for(uint32_t n=0;n<=128;n++)for(uint32_t s=0;s<=128;s++)
        if(rattle_boot_record_next(p,n,s)!=want_next(p,n,s))return 5;
    const uint32_t edge[]={0,1,3,4,19,20,24,65511,65512,65532,65535,65536,65537,UINT32_MAX};
    for(unsigned p=0;p<14;p++)for(unsigned n=0;n<14;n++)for(unsigned s=0;s<14;s++)
        if(rattle_boot_record_next(edge[p],edge[n],edge[s])!=want_next(edge[p],edge[n],edge[s]))return 6;
    if(!trust19_map_test()||!allocator_test())return 7;
    return 0;
}
