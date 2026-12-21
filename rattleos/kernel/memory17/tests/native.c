#include <stdint.h>
extern uint32_t rattle_mem_owner_step(uint32_t,uint32_t,uint32_t,uint32_t);
extern uint64_t rattle_mem_flags(uint32_t);
extern uint32_t rattle_mem_pair_ok(uint32_t,uint32_t);
static uint32_t expected(uint32_t r,uint32_t e,uint32_t q,uint32_t u) {
    static const uint8_t table[4][7]={{0,2,4,0,0,0,0},{0,0,0,3,1,0,0},
        {0,0,0,0,0,2,0},{0,0,0,0,0,0,1}};
    return r<4&&e<7&&q==1&&u==1?table[r][e]:0;
}
int main(void) {
    const uint32_t xs[]={0,1,2,3,4,5,6,7,UINT32_MAX};
    for(unsigned a=0;a<9;a++)for(unsigned b=0;b<9;b++)
    for(unsigned c=0;c<9;c++)for(unsigned d=0;d<9;d++)
        if(rattle_mem_owner_step(xs[a],xs[b],xs[c],xs[d])!=expected(xs[a],xs[b],xs[c],xs[d]))return 1;
    for(uint32_t i=0;i<256;i++){
        uint64_t f=0;
        if(i==0||i==4||i==12)f=(1ull<<63)|3;
        if(i==8)f=(1ull<<63)|1;
        if(i==5||i==14)f=(1ull<<63)|7;
        if(i==9)f=5;
        if(rattle_mem_flags(i)!=f)return 2;
    }
    if(rattle_mem_flags(UINT32_MAX))return 3;
    for(uint32_t i=0;i<=4096;i++)for(uint32_t j=0;j<=4096;j++)
        if(rattle_mem_pair_ok(i,j)!=(uint32_t)(i>=512&&i<4096&&j>=512&&j<4096&&i!=j))return 4;
    if(rattle_mem_pair_ok(UINT32_MAX,512)||rattle_mem_pair_ok(512,UINT32_MAX)||
       rattle_mem_pair_ok(UINT32_MAX,UINT32_MAX))return 5;
    return 0;
}
