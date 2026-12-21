#include "trust19/map_test.inc"
static int map_from_boot(uint32_t addr) {
    if(rattle_boot_boot_span(addr,52)!=1)return 0;
    const uint8_t *p=(const uint8_t *)(uintptr_t)addr;
    uint32_t flags=rd32(p);
    if(!(flags&(1u<<6))||((flags&(1u<<3))&&rd32(p+20)!=0))return 0;
    uint32_t len=rd32(p+44),map=rd32(p+48);
    if(rattle_boot_boot_span(map,len)!=1)return 0;
    return init_map((const uint8_t *)(uintptr_t)map,len);
}
