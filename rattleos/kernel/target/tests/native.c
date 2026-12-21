#include <stdint.h>
extern uint32_t rattle_rfx_qualify(uint32_t,uint32_t,uint32_t,uint32_t,uint32_t);
extern const uint8_t native_a[],native_b[];
extern uint64_t rfx_native_call(const uint8_t *,uint64_t,uint64_t,uint64_t);
static int check(uint64_t a,uint64_t b,uint64_t q) {
    uint64_t left=b<=a?a-b:0,want=left<=q?left:q;
    return rfx_native_call(native_a,a,b,q)==want&&rfx_native_call(native_b,a,b,q)==want;
}
static uint64_t next(uint64_t *seed) {
    *seed^=*seed<<13;*seed^=*seed>>7;*seed^=*seed<<17;return *seed;
}
int main(void) {
    const uint32_t values[]={0,1,2,3,4,15,16,17,20,21,22,UINT32_MAX};
    for(unsigned a=0;a<12;a++)for(unsigned b=0;b<12;b++)for(unsigned c=0;c<12;c++)
    for(unsigned d=0;d<12;d++)for(unsigned e=0;e<12;e++){
        uint32_t s=values[a],f=values[b],r=values[c],w=values[d],h=values[e];
        if(rattle_rfx_qualify(s,f,r,w,h)!=(uint32_t)(s==16&&f>=21&&r>=4&&w>=3&&h==0))return 1;
    }
    const uint64_t edge[]={0,1,2,31,32,255,256,1023,1024,(1ull<<63)-1,1ull<<63,UINT64_MAX-1,UINT64_MAX};
    for(unsigned i=0;i<13;i++)for(unsigned j=0;j<13;j++)for(unsigned k=0;k<13;k++)
        if(!check(edge[i],edge[j],edge[k]))return 2;
    uint64_t seed=0xd27eb2f3ae559477ull;
    for(unsigned i=0;i<100000;i++){
        uint64_t a=next(&seed),b=next(&seed),q=next(&seed);
        if(!check(a,b,q))return 3;
    }
    return 0;
}
