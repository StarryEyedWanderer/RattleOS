// Exercise actual privileged C bridge with synthetic frames and device I/O.
// No assembly entry, real CPU privilege or hardware is simulated/claimed.
#include <stdint.h>
#include <stddef.h>
#include "sched/scheduler.h"
#include "admission/sha256.h"
#define USER_BASE 0x40000000ull
#define USER_TOP 0x40200000ull
#define USER_PAGES 512u
#define RETURN_SENTINEL (USER_BASE+4096ull)
#define EXITED 1u
#define TIMEOUT 3u
#define D21_UART 1u
extern uint32_t rattle_admit(uint32_t,uint32_t,uint32_t);
extern uint32_t rattle_device_port_allowed(uint32_t,uint32_t,uint32_t);
static uint32_t user_phys[USER_PAGES]={1,[USER_PAGES-1]=2};
static uint64_t code_page[512],stack_page[512];
static uint64_t user_result;static uint32_t user_kind;
static uint32_t reads,writes;static uint8_t last_byte,uart_status=0x20;
static int quiet=1;
static int irq18_quiet(void){return quiet;}
static int allocated(uint32_t p){return p==1||p==2;}
static volatile uint32_t *page_words(uint32_t p){return (volatile uint32_t *)(p==1?code_page:stack_page);}
static int d21_try_r8(uint32_t dev,uint32_t port,uint8_t *v){
    if(rattle_device_port_allowed(dev,port,1)!=1)return 0;
    if(dev!=D21_UART||port!=0x3fd)return 0;
    reads++;*v=uart_status;return 1;
}
static int d21_try_w8(uint32_t dev,uint32_t port,uint8_t v){
    if(rattle_device_port_allowed(dev,port,2)!=1)return 0;
    if(dev!=D21_UART||port!=0x3f8)return 0;
    writes++;last_byte=v;return 1;
}
#include "sys22/runtime.inc"
static struct irq_frame frame(uint64_t nr,uint64_t a,uint64_t b,uint64_t offset) {
    return (struct irq_frame){.rax=nr,.rdi=a,.rsi=b,.rdx=b,.r8=nr,.rip=USER_BASE+offset,
        .rcx=USER_BASE+offset,.rsp=USER_TOP-8,.cs=0x23,.ss=0x1b,.vector=256,.rflags=0x202,.r11=0x202};
}
static void prepare_pages(void){
    for(unsigned i=0;i<512;i++)code_page[i]=stack_page[i]=0;
    uint8_t *code=(uint8_t *)code_page;
    for(unsigned i=0;i<S22_BYTES;i++)code[i]=sys22_shim[i];
    stack_page[511]=RETURN_SENTINEL;
}
int main(void) {
    struct s22_grant g={2,1};struct irq_frame f=frame(2,65,0,14);
    s22_ready=1;
    if(!s22_admit(sys22_shim,S22_BYTES,1,2,0,g)||s22_admit(sys22_shim,S22_BYTES,0,2,0,g)||
       s22_admit(sys22_shim,S22_BYTES,1,1,0,g)||s22_admit(sys22_shim,S22_BYTES-1,1,2,0,g)||
       s22_admit(sys22_shim,S22_BYTES,1,2,1,g)||s22_admit(sys22_shim,S22_BYTES,1,2,0,(struct s22_grant){2,3})||
       s22_dispatch(&f)||writes||reads)return 1;
    uint8_t corrupted[S22_BYTES];for(unsigned i=0;i<S22_BYTES;i++)corrupted[i]=sys22_shim[i];corrupted[13]^=1;
    if(s22_admit(corrupted,S22_BYTES,1,2,0,g))return 2;
    if(!s22_begin(g,2,65,0)||s22_begin(g,2,65,0))return 3;
    // These malicious/incorrect synthetic frames must not debit or emit.
    for(unsigned i=0;i<14;i++){
        f=frame(2,65,0,14);
        switch(i){
        case 0:f.error=1;break;case 1:f.rsp--;break;case 2:f.rip++;break;
        case 3:f.rip=f.rcx=USER_BASE+19;break;case 4:f.rax+=1ull<<32;break;
        case 5:f.rdi=66;break;case 6:f.rsi=1;break;case 7:f.rdx=1;break;
        case 8:f.r8=3;break;case 9:f.vector=14;break;case 10:f.cs=8;break;
        case 11:f.ss=0x10;break;case 12:f.r11=0;break;case 13:quiet=0;break;
        }
        if(s22_dispatch(&f)||reads||writes||s22_current.left!=1||s22_current.attempts)return 4;
        quiet=1;
    }
    f=frame(2,65,0,14);
    if(!s22_dispatch(&f)||f.rax!=1||writes!=1||reads!=1||last_byte!=65||s22_current.left)return 5;
    f=frame(2,65,0,14);if(s22_dispatch(&f)||writes!=1)return 6;
    f=frame(2,65,0,19);if(!s22_dispatch(&f)||f.rax!=S22_EBUDGET||writes!=1||reads!=1)return 7;
    f=frame(2,65,0,19);if(s22_dispatch(&f)||writes!=1)return 8;
    prepare_pages();user_kind=EXITED;user_result=S22_EBUDGET;
    if(!s22_end(sys22_shim,g)||s22_active||s22_current.left||s22_completed!=1||s22_last.first!=1||
       s22_last.last!=S22_EBUDGET||s22_attempts!=2||s22_charged!=1||s22_emitted!=1||s22_denied!=1||s22_iofail)return 9;
    // Actual bounded poll failure before any write. Both responses precise.
    reads=writes=0;uart_status=0;
    if(!s22_begin(g,2,65,0))return 10;
    f=frame(2,65,0,14);if(!s22_dispatch(&f)||f.rax!=S22_EIO||reads!=65536||writes)return 11;
    f=frame(2,65,0,19);if(!s22_dispatch(&f)||f.rax!=S22_EBUDGET||reads!=65536||writes)return 12;
    user_kind=EXITED;user_result=S22_EBUDGET;
    if(!s22_end(sys22_shim,g)||s22_last.iofail!=1||s22_last.denied!=2||s22_last.emitted)return 13;
    // Two calls with query profile then reject a changed stack observation.
    g=(struct s22_grant){1,2};if(!s22_begin(g,3,0,0))return 14;
    f=frame(3,0,0,14);if(!s22_dispatch(&f)||f.rax!=1)return 15;
    f=frame(3,0,0,19);if(!s22_dispatch(&f)||f.rax)return 16;
    stack_page[0]=1;user_result=0;
    if(s22_end(sys22_shim,g)||s22_active||s22_current.left||s22_last_ok)return 17;
    // Timeout after one call leaves no active grant or successful result.
    prepare_pages();if(!s22_begin(g,3,0,0))return 18;
    f=frame(3,0,0,14);if(!s22_dispatch(&f))return 19;
    user_kind=TIMEOUT;user_result=0;
    if(!s22_end(sys22_shim,g)||s22_active||s22_current.left||s22_last_ok||s22_incomplete!=1)return 20;
    return 0;
}
