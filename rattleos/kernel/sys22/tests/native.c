#include <stdint.h>
#include <stddef.h>
#include "sys22/policy.inc"
#define X UINT64_MAX
static uint32_t oracle(uint32_t cap,uint32_t left,uint64_t n,uint64_t a,uint64_t b) {
    if(cap<1||cap>2||left>2)return 0;
    if(!left)return 1;
    switch(n){
    case 1:return a||b?3:5;
    case 2:return cap==1?4:(a<32||a>126||b?3:6);
    case 3:return a||b?3:7;
    default:return 2;
    }
}
static uint64_t expected_reply(uint32_t action,uint32_t left) {
    static const uint64_t v[]={X-5,X,X-1,X-2,X-3,65536,1,0,X-4};
    if(action==7)return left<=1?left:X-5;
    return action<9?v[action]:X-5;
}
static uint32_t effects;static uint8_t last_byte;static int fail_emit;
static int emit(uint8_t b){if(fail_emit)return 0;effects++;last_byte=b;return 1;}
int main(void) {
    static const uint32_t capvals[]={0,1,2,3,4,UINT32_MAX,0x80000000u};
    static const uint32_t leftvals[]={0,1,2,3,4,UINT32_MAX,0x80000000u};
    static const uint64_t wide[]={0,1,2,3,4,31,32,33,65,125,126,127,255,256,0x100000000ull,0x100000001ull,0x100000002ull,1ull<<63,X};
    // 49 grant + 49*19^3 full-width route cases, plus dense ASCII grid.
    for(unsigned i=0;i<7;i++)for(unsigned j=0;j<7;j++) {
        uint32_t c=capvals[i],l=leftvals[j];
        if(rattle_sys22_grant(c,l)!=(uint32_t)(c>=1&&c<=2&&l>=1&&l<=2))return 1;
        for(unsigned n=0;n<19;n++)for(unsigned a=0;a<19;a++)for(unsigned b=0;b<19;b++)
            if(rattle_sys22_route(c,l,wide[n],wide[a],wide[b])!=oracle(c,l,wide[n],wide[a],wide[b]))return 2;
    }
    for(uint32_t c=0;c<4;c++)for(uint32_t l=0;l<4;l++)for(uint64_t n=0;n<8;n++)
        for(uint64_t a=0;a<256;a++)for(uint64_t b=0;b<3;b++)
            if(rattle_sys22_route(c,l,n,a,b)!=oracle(c,l,n,a,b))return 3;
    for(uint32_t a=0;a<12;a++)for(uint32_t l=0;l<8;l++)
        if(rattle_sys22_reply(a,l)!=expected_reply(a,l))return 4;
    for(unsigned i=0;i<7;i++)for(unsigned j=0;j<7;j++)
        if(rattle_sys22_reply(capvals[i],leftvals[j])!=expected_reply(capvals[i],leftvals[j]))return 5;
    for(uint32_t seen=0;seen<5;seen++)for(uint64_t pc=0;pc<256;pc++)
        if(rattle_sys22_trace(seen,pc)!=(seen==0&&pc==14?1u:seen==1&&pc==19?2u:0u))return 6;
    if(rattle_sys22_trace(0,0x10000000eull)||rattle_sys22_trace(1,X)||rattle_sys22_trace(UINT32_MAX,14))return 7;
    // Actual policy adapter against mock byte output in two-call sequences.
    // Denied requests do not emit; every nonexhausted request pays one credit.
    for(uint32_t c=1;c<=2;c++)for(uint32_t l=1;l<=2;l++)for(uint64_t n=0;n<8;n++)
        for(uint64_t a=0;a<256;a++)for(uint64_t b=0;b<2;b++)for(fail_emit=0;fail_emit<2;fail_emit++) {
            struct s22_account s;uint32_t left=l,emits=0,errors=0,iofail=0;
            effects=0;last_byte=0;if(!s22_init(&s,(struct s22_grant){c,l}))return 8;
            uint64_t result=0,first=0;
            for(unsigned i=0;i<2;i++) {
                uint32_t action=oracle(c,left,n,a,b);if(left)left--;
                if(action==6){if(fail_emit){action=8;iofail++;}else emits++;}
                if(action<=4||action==8)errors++;
                uint64_t want=expected_reply(action,left);
                if(!s22_apply(&s,n,a,b,emit,&result)||result!=want||s.left!=left||s.attempts!=i+1||
                   s.charged!=l-left||s.emitted!=emits||s.denied!=errors||s.iofail!=iofail||effects!=emits||
                   (emits&&last_byte!=(uint8_t)a))return 9;
                if(!i)first=want;
                if(s.first!=first||s.last!=want)return 10;
            }
            uint64_t sentinel=0x1234;
            if(s22_apply(&s,n,a,b,emit,&sentinel)||sentinel!=0x1234||effects!=emits||s.left||s.attempts!=2)return 11;
        }
    struct s22_account bad={0};uint64_t out=0xf00d;effects=0;
    if(s22_init(&bad,(struct s22_grant){0,2})||s22_apply(&bad,2,65,0,emit,&out)||out!=0xf00d||effects)return 12;
    return 0;
}
