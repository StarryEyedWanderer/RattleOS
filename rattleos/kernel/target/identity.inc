// RFX-2 is a build-qualified, exact-image development profile, not generic ELF.
#define RFX_BYTES 83u
#define RFX_STACK 16u
#define RFX_FUEL 21u
#define RFX_READS 4u
#define RFX_WRITES 3u
extern const uint8_t rfx_code_a[RFX_BYTES],rfx_code_b[RFX_BYTES];
extern uint32_t rattle_rfx_qualify(uint32_t,uint32_t,uint32_t,uint32_t,uint32_t);
extern void enter_user_floor(uint64_t,uint64_t,uint64_t,uint64_t,uint64_t,uint64_t,uint64_t);
struct rfx_grant {uint32_t stack,fuel,reads,writes,heap;};
static const struct rfx_grant rfx_minimum={RFX_STACK,RFX_FUEL,RFX_READS,RFX_WRITES,0};
static uint32_t rfx_ready;
static uint64_t rfx_completed;
static const uint8_t rfx_ids[2][32]={
    {0x7f,0xa8,0x6b,0x18,0x9c,0x68,0x4e,0xd1,0x09,0x9c,0xbc,0x4e,0x32,0xf0,0xd1,0x84,0xd1,0x25,0x89,0x19,0x4c,0x78,0x92,0x74,0x8f,0xa0,0x2f,0xed,0x11,0xe9,0xbc,0x6d},
    {0x63,0xf0,0xe3,0xa5,0xb5,0xf3,0x68,0xd7,0xeb,0xf9,0x77,0xc3,0x59,0x0d,0x75,0x7e,0x58,0xd4,0xe5,0xa8,0x1a,0x24,0x10,0x0a,0x4c,0x36,0x44,0x95,0xe5,0x39,0x70,0xcd}
};
static int rfx_exact(const uint8_t *p,size_t n,unsigned which) {
    if(!p||which>1||n!=RFX_BYTES)return 0;
    uint8_t hash[32];sha256(p,n,hash);
    return bytes_equal(hash,rfx_ids[which],32);
}
static int rfx_admission(const uint8_t *p,size_t n,uint32_t mode,uint32_t pages,unsigned which,struct rfx_grant g) {
    return rfx_ready && rattle_admit(mode,(uint32_t)rfx_exact(p,n,which),pages)==1 &&
           rattle_rfx_qualify(g.stack,g.fuel,g.reads,g.writes,g.heap)==1;
}
static uint64_t rfx_result(uint64_t limit,uint64_t used,uint64_t request) {
    uint64_t left=used<=limit?limit-used:0;
    return left<=request?left:request;
}
// A post-return observation, not a proof of every intervening hardware effect.
// The caller return slot is outside the 16 additional bytes. All other stack
// bytes must remain zero. Code remains identical after the call.
static int rfx_return_check(const uint8_t *src,uint64_t a,uint64_t b,uint64_t c) {
    if(!allocated(user_phys[0])||!allocated(user_phys[USER_PAGES-1]))return 0;
    volatile const uint8_t *code=(volatile const uint8_t *)page_words(user_phys[0]);
    volatile const uint64_t *stack=(volatile const uint64_t *)page_words(user_phys[USER_PAGES-1]);
    for(size_t i=0;i<4096;i++)if(code[i]!=(i<RFX_BYTES?src[i]:0))return 0;
    for(unsigned i=0;i<509;i++)if(stack[i])return 0;
    return stack[511]==RETURN_SENTINEL && user_result==rfx_result(a,b,c);
}
