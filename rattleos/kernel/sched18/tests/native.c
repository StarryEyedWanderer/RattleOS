#include <stdint.h>
extern uint32_t rattle_irq_worker_grant(uint32_t,uint32_t);
extern uint32_t rattle_irq_budget_after(uint32_t);
extern uint32_t rattle_irq_route(uint32_t,uint64_t,uint32_t,uint32_t);
extern uint32_t rattle_pick(uint32_t,uint32_t,uint32_t);
static uint32_t expected(uint32_t c,uint64_t v,uint32_t obs,uint32_t exact) {
    if(obs!=1||exact>1||(c!=0&&c!=3))return 0;
    switch(v){case 32:return 2;case 36:return 3;case 39:return 4;case 47:return 5;}
    if(c==0)return v==3?1:v==14&&exact?6:0;
    return v==14&&exact?7:8;
}
int main(void) {
    const uint32_t ids[]={0,1,2,3,4,UINT32_MAX};
    for(unsigned i=0;i<6;i++){
        for(uint32_t n=0;n<=1001;n++)
            if(rattle_irq_worker_grant(ids[i],n)!=((ids[i]==1||ids[i]==2)&&n<=1000?n:0))return 1;
        if(rattle_irq_worker_grant(ids[i],UINT32_MAX))return 2;
    }
    for(uint32_t n=0;n<65536;n++)if(rattle_irq_budget_after(n)!=(n?n-1:0))return 3;
    for(uint32_t n=UINT32_MAX-1023;n!=UINT32_MAX;n++)if(rattle_irq_budget_after(n)!=n-1)return 4;
    if(rattle_irq_budget_after(UINT32_MAX)!=UINT32_MAX-1)return 5;
    const uint32_t bits[]={0,1,2,UINT32_MAX};
    const uint64_t extreme[]={0x100000020ull,1ull<<63,UINT64_MAX};
    // all architectural and synthesized vectors plus deliberately wide values
    for(unsigned c=0;c<6;c++)for(unsigned o=0;o<4;o++)for(unsigned e=0;e<4;e++){
        for(uint64_t v=0;v<=256;v++)
            if(rattle_irq_route(ids[c],v,bits[o],bits[e])!=expected(ids[c],v,bits[o],bits[e]))return 6;
        for(unsigned i=0;i<3;i++)
            if(rattle_irq_route(ids[c],extreme[i],bits[o],bits[e])!=expected(ids[c],extreme[i],bits[o],bits[e]))return 7;
    }
    // Compose the actual old selector with the actual new debit/grant leaves.
    // Every pair of small budgets must drain exactly, with no expired selection.
    for(uint32_t a=0;a<=64;a++)for(uint32_t b=0;b<=64;b++){
        uint32_t q[3]={0,rattle_irq_worker_grant(1,a),rattle_irq_worker_grant(2,b)};
        uint32_t ran[3]={0},cur=0;
        for(uint32_t i=0;i<3*(a+b)+3&&(q[1]||q[2]);i++){
            if(cur){
                if(cur>2||!q[cur])return 8;
                q[cur]=rattle_irq_budget_after(q[cur]);ran[cur]++;
            }
            cur=rattle_pick(cur,q[1]!=0,q[2]!=0);
            if(cur>2||(cur&&!q[cur]))return 9;
        }
        if(q[1]||q[2]||ran[1]!=a||ran[2]!=b)return 10;
    }
    return 0;
}
