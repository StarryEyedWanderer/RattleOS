#include "scheduler.h"
#include "serial_ring.h"
static uint8_t stacks[2][STACK_BYTES] __attribute__((aligned(16)));
static struct ring r;
static uint32_t expected(uint32_t cur,uint32_t a,uint32_t b) {
    if(cur>=TASKS) return 0;
    uint32_t allowed[3]={1,a==1,b==1};
    for(uint32_t k=1;k<=3;k++) {
        uint32_t p=(cur+k)%3;
        if(allowed[p]) return p;
    }
    return UINT32_MAX;
}
int main(void) {
    uint32_t vals[]={0,1,2,3,4,511,4096,UINT32_MAX};
    for(uint32_t p=0;p<=4097;p++)
        for(unsigned i=0;i<8;i++) for(unsigned j=0;j<8;j++)
            if(rattle_pick(p,vals[i],vals[j])!=expected(p,vals[i],vals[j])) return 1;
    uint32_t x=0x124381b9u;
    for(unsigned i=0;i<100000;i++) {
        x=x*1664525u+1013904223u; uint32_t c=x;
        x=x*1664525u+1013904223u; uint32_t a=x;
        x=x*1664525u+1013904223u; uint32_t b=x;
        if(rattle_pick(c,a,b)!=expected(c,a,b))return 2;
        if(rattle_pick(c&7,a&3,b&3)!=expected(c&7,a&3,b&3))return 3;
    }
    // Verify each runnable-set cycle visits every runnable task once.
    for(uint32_t a=0;a<=1;a++)for(uint32_t b=0;b<=1;b++) {
        uint32_t cur=0,seen=1;
        for(uint32_t k=0;k<a+b;k++) {
            cur=checked_pick(cur,a,b);
            if(cur>=TASKS || (seen&(1u<<cur))) return 4;
            seen|=1u<<cur;
        }
        if(checked_pick(cur,a,b)!=0 || seen!=(1u|(a<<1)|(b<<2))) return 5;
    }
    if(checked_pick(3,1,1)!=UINT32_MAX || checked_pick(0,2,1)!=UINT32_MAX) return 6;
    for(uint32_t id=1;id<=2;id++) {
        struct irq_frame *f=make_frame(stacks[id-1],id,0x100123);
        if((uintptr_t)f+sizeof *f!=f->rsp || (f->rsp&15)!=8 || f->rdi!=id ||
           f->rip!=0x100123 || f->rflags!=0x202 || f->cs!=8 || f->ss!=0x10 ||
           *(uint64_t *)stacks[id-1]!=GUARD || f->r15 || f->error || f->vector) return 7;
    }
    // Ring wraparound, FIFO order and overflow handling.
    if(rx_pop(&r)!=-1)return 8;
    for(unsigned round=0;round<8;round++) {
        for(unsigned i=0;i<RX_SIZE-1;i++)rx_push(&r,(uint8_t)(i+round));
        rx_push(&r,0x99);
        if(r.dropped!=round+1)return 9;
        for(unsigned i=0;i<RX_SIZE-1;i++)if(rx_pop(&r)!=(uint8_t)(i+round))return 10;
        if(rx_pop(&r)!=-1)return 11;
    }
    return 0;
}
