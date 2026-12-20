#ifndef GATE_IDENTITY_H
#define GATE_IDENTITY_H
#include "sha256.h"
#include "package_id.h"
extern uint32_t rattle_admit(uint32_t mode,uint32_t identity,uint32_t grant);
static uint32_t exact_package(const uint8_t *p,size_t n) {
    if(n!=RPK_SIZE || !p) return 0;
    uint8_t h[32]; sha256(p,n,h);
    return (uint32_t)bytes_equal(h,package_id,32);
}
static int gate_decision(const uint8_t *p,size_t n,uint32_t mode,uint32_t grant) {
    return rattle_admit(mode,exact_package(p,n),grant)==1;
}
#endif
