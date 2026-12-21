#include <stdint.h>
extern uint32_t rattle_loader_advance(uint32_t,uint32_t,uint32_t);
static uint32_t expected(uint32_t p,uint32_t e,uint32_t v) {
    return v==1 && p<6 && e==p+1 ? e:0;
}
int main(void) {
    static const uint32_t edge[]={0,1,2,3,4,5,6,7,8,UINT32_MAX-1,UINT32_MAX};
    for(unsigned p=0;p<11;p++)for(unsigned e=0;e<11;e++)for(unsigned v=0;v<11;v++)
        if(rattle_loader_advance(edge[p],edge[e],edge[v])!=expected(edge[p],edge[e],edge[v]))return 1;
    for(uint32_t p=0;p<64;p++)for(uint32_t e=0;e<64;e++)for(uint32_t v=0;v<64;v++)
        if(rattle_loader_advance(p,e,v)!=expected(p,e,v))return 2;
    uint32_t phase=0;
    for(uint32_t event=1;event<=6;event++) {
        phase=rattle_loader_advance(phase,event,1);
        if(phase!=event)return 3;
    }
    if(rattle_loader_advance(phase,7,1)||rattle_loader_advance(UINT32_MAX,0,1))return 4;
    return 0;
}
