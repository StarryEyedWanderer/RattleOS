#include "sys22/policy.inc"
#define S22_BYTES 20u
#define S22_EBUDGET UINT64_MAX
#define S22_ENOSYS (UINT64_MAX-1)
#define S22_EINVAL (UINT64_MAX-2)
#define S22_ECAP (UINT64_MAX-3)
#define S22_EIO (UINT64_MAX-4)
extern const uint8_t sys22_shim[S22_BYTES];
static const uint8_t s22_hash[32]={0x39,0x03,0x22,0x1b,0xa4,0x45,0xa7,0xf8,0xdf,0x21,0x5b,0xd6,0x8e,0x6f,0xcb,0xcd,0xcd,0x3a,0x8d,0xa0,0x76,0xbc,0x1d,0x30,0x2d,0x84,0x3d,0x0e,0x89,0x2a,0xe0,0x14};
static uint32_t s22_ready,s22_active,s22_last_ok;
static uint64_t s22_nr,s22_a,s22_b;
static struct s22_account s22_current,s22_last;
static uint64_t s22_completed,s22_attempts,s22_charged,s22_emitted,s22_denied,s22_iofail,s22_incomplete;
static int s22_exact(const uint8_t *p,size_t n) {
    if(!p||n!=S22_BYTES)return 0;
    uint8_t d[32];sha256(p,n,d);return bytes_equal(d,s22_hash,32);
}
static int s22_admit(const uint8_t *p,size_t n,uint32_t mode,uint32_t pages,
                     unsigned which,struct s22_grant g) {
    return s22_ready&&!which&&rattle_admit(mode,(uint32_t)s22_exact(p,n),pages)==1&&
           rattle_sys22_grant(g.cap,g.credits)==1;
}
// Bounded UART observations; on timeout/error before OUT, no byte is sent.
// This is a port-acceptance observation, not a guarantee of external delivery.
static int s22_emit(uint8_t byte) {
    for(uint32_t left=65536;left;left=rattle_irq_budget_after(left)) {
        uint8_t status;
        if(!d21_try_r8(D21_UART,0x3fd,&status))return 0;
        if(status==255)return 0;
        if(status&0x20)return d21_try_w8(D21_UART,0x3f8,byte);
    }
    return 0;
}
static int s22_begin(struct s22_grant g,uint64_t nr,uint64_t a,uint64_t b) {
    if(s22_active||!irq18_quiet()||!s22_init(&s22_current,g))return 0;
    s22_nr=nr;s22_a=a;s22_b=b;s22_active=1;s22_last_ok=0;return 1;
}
// Invoked only from the observed, IRQ-disabled ring-3 frame. No user addresses
// are dereferenced. All old leaf profiles keep zero syscall authority.
static int s22_dispatch(struct irq_frame *f) {
    if(!s22_active||!irq18_quiet()||f->vector!=256||f->error||f->cs!=0x23||f->ss!=0x1b||
       f->rsp!=USER_TOP-8||f->rip<USER_BASE||f->rcx!=f->rip||f->rflags!=f->r11||
       f->rax!=s22_nr||f->rdi!=s22_a||f->rsi!=s22_b||f->rdx!=s22_b||f->r8!=s22_nr)return 0;
    uint32_t next=rattle_sys22_trace(s22_current.attempts,f->rip-USER_BASE);
    if(!next||next!=s22_current.attempts+1)return 0;
    uint64_t response;
    if(!s22_apply(&s22_current,f->rax,f->rdi,f->rsi,s22_emit,&response))return 0;
    f->rax=response;return 1;
}
// Called immediately after the common privileged return, before page reclamation.
// Both observed calls and the sentinel return must agree with the exact fixture.
static int s22_end(const uint8_t *src,struct s22_grant g) {
    if(!s22_active||!irq18_quiet())return 0;
    s22_active=0;
    s22_last=s22_current;
    s22_attempts+=s22_current.attempts;s22_charged+=s22_current.charged;
    s22_emitted+=s22_current.emitted;s22_denied+=s22_current.denied;s22_iofail+=s22_current.iofail;
    int ok=1;
    if(user_kind==EXITED) {
        ok=s22_current.attempts==2&&s22_current.cap==g.cap&&s22_current.charged==g.credits&&
           !s22_current.left&&s22_current.emitted<=s22_current.charged&&user_result==s22_current.last&&
           allocated(user_phys[0])&&allocated(user_phys[USER_PAGES-1]);
        if(ok) {
            volatile const uint8_t *code=(volatile const uint8_t *)page_words(user_phys[0]);
            volatile const uint64_t *stack=(volatile const uint64_t *)page_words(user_phys[USER_PAGES-1]);
            for(size_t i=0;i<4096;i++)if(code[i]!=(i<S22_BYTES?src[i]:0))ok=0;
            for(unsigned i=0;i<511;i++)if(stack[i])ok=0;
            if(stack[511]!=RETURN_SENTINEL)ok=0;
        }
        if(ok){s22_last_ok=1;s22_completed++;}
    } else s22_incomplete++;
    s22_current=(struct s22_account){0};s22_nr=s22_a=s22_b=0;
    return ok;
}
