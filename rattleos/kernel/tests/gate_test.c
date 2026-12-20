#include "gate_identity.h"
extern const uint8_t rpk_start[],rpk_end[],raw_elf_start[],raw_elf_end[];
extern uint32_t ref_status(uint64_t,uint64_t,uint64_t);
extern uint64_t ref_after(uint64_t,uint64_t,uint64_t);
static uint8_t forged[RPK_SIZE];
int main(void) {
    // Independent SHA-256 known-answer cases (empty, "abc", 56-byte padding).
    static const uint8_t empty[32]={0xe3,0xb0,0xc4,0x42,0x98,0xfc,0x1c,0x14,0x9a,0xfb,0xf4,0xc8,0x99,0x6f,0xb9,0x24,0x27,0xae,0x41,0xe4,0x64,0x9b,0x93,0x4c,0xa4,0x95,0x99,0x1b,0x78,0x52,0xb8,0x55};
    static const uint8_t abc[32]={0xba,0x78,0x16,0xbf,0x8f,0x01,0xcf,0xea,0x41,0x41,0x40,0xde,0x5d,0xae,0x22,0x23,0xb0,0x03,0x61,0xa3,0x96,0x17,0x7a,0x9c,0xb4,0x10,0xff,0x61,0xf2,0x00,0x15,0xad};
    static const uint8_t pad[32]={0x24,0x8d,0x6a,0x61,0xd2,0x06,0x38,0xb8,0xe5,0xc0,0x26,0x93,0x0c,0x3e,0x60,0x39,0xa3,0x3c,0xe4,0x59,0x64,0xff,0x21,0x67,0xf6,0xec,0xed,0xd4,0x19,0xdb,0x06,0xc1};
    uint8_t h[32];
    sha256((const uint8_t *)"",0,h);if(!bytes_equal(h,empty,32))return 1;
    sha256((const uint8_t *)"abc",3,h);if(!bytes_equal(h,abc,32))return 2;
    sha256((const uint8_t *)"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq",56,h);if(!bytes_equal(h,pad,32))return 3;
    static const uint32_t e[]={0,1,2,3,7,UINT32_MAX};
    for(unsigned m=0;m<6;m++)for(unsigned i=0;i<6;i++)for(unsigned g=0;g<6;g++) {
        uint32_t expected=e[m]==1&&e[i]==1&&e[g]>=2;
        if(rattle_admit(e[m],e[i],e[g])!=expected)return 4;
    }
    for(uint32_t m=0;m<64;m++)for(uint32_t i=0;i<64;i++)for(uint32_t g=0;g<64;g++) {
        uint32_t expected=m==1&&i==1&&g>=2;
        if(rattle_admit(m,i,g)!=expected)return 5;
    }
    if(((size_t)((uintptr_t)rpk_end-(uintptr_t)rpk_start))!=RPK_SIZE || !gate_decision(rpk_start,RPK_SIZE,1,2))return 6;
    if(gate_decision(rpk_start,RPK_SIZE,0,2)||gate_decision(rpk_start,RPK_SIZE,1,1)||
       gate_decision(rpk_start,RPK_SIZE-1,1,2)||gate_decision(raw_elf_start,((size_t)((uintptr_t)raw_elf_end-(uintptr_t)raw_elf_start)),1,2))return 7;
    for(size_t i=0;i<RPK_SIZE;i++)forged[i]=rpk_start[i];
    forged[FORGE_BYTE_OFF]^=1;
    if(gate_decision(forged,RPK_SIZE,1,2))return 8;
    for(unsigned i=0;i<64;i++)forged[FORGE_DIGEST_OFF+i]=forged_digest[i];
    if(gate_decision(forged,RPK_SIZE,1,2))return 9;
    if(ref_status(100,20,30)!=0||ref_after(100,20,30)!=50)return 10;
    if(ref_status(100,20,81)!=3||ref_after(100,20,81)!=20)return 11;
    if(ref_status(UINT64_MAX,UINT64_MAX-1,2)!=3||ref_after(UINT64_MAX,UINT64_MAX-1,2)!=UINT64_MAX-1)return 12;
    return 0;
}
