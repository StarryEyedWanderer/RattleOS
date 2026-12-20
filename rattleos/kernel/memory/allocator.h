#ifndef ALLOCATOR_H
#define ALLOCATOR_H
#include <stdint.h>
#define FIRST 512u
#define LAST 4096u
#define PAGE_SIZE 4096u
#define FREE 0u
#define USED 1u
#define UNAVAILABLE 2u
#define ALLOC 1u
#define RELEASE 2u
extern uint32_t rattle_transition(uint32_t page, uint32_t state, uint32_t op);
static uint8_t states[LAST];
#ifdef HOST_TEST
static uint32_t mock_ram[LAST-FIRST][PAGE_SIZE/4];
#endif
static volatile uint32_t *page_words(uint32_t p) {
#ifdef HOST_TEST
    return mock_ram[p-FIRST];
#else
    return (volatile uint32_t *)(uintptr_t)((uint64_t)p*PAGE_SIZE);
#endif
}
static uint32_t rd32(const uint8_t *s) {
    return (uint32_t)s[0] | ((uint32_t)s[1]<<8) | ((uint32_t)s[2]<<16) | ((uint32_t)s[3]<<24);
}
static uint64_t rd64(const uint8_t *s) {
    return (uint64_t)rd32(s) | ((uint64_t)rd32(s+4)<<32);
}
// Two passes: mark wholly usable pages, then exclude every overlapping non-RAM
// descriptor, regardless of record order. All errors invalidate the entire pool.
static int init_map(const uint8_t *m, uint32_t length) {
    for (uint32_t p=0;p<LAST;p++) states[p]=UNAVAILABLE;
    if (!m || !length || length>65536) return 0;
    for (unsigned pass=0;pass<2;pass++) {
        for (uint32_t pos=0;pos<length;) {
            if (length-pos<4) goto invalid;
            uint32_t size=rd32(m+pos);
            if (size<20 || size>length-pos-4) goto invalid;
            const uint8_t *s=m+pos+4;
            uint64_t base=rd64(s), span=rd64(s+8), end=base+span;
            uint32_t type=rd32(s+16);
            if (end<base) goto invalid;
            if (span && ((pass==0 && type==1) || (pass==1 && type!=1))) {
                for (uint32_t p=FIRST;p<LAST;p++) {
                    uint64_t start=(uint64_t)p*PAGE_SIZE, stop=start+PAGE_SIZE;
                    if (pass==0 && start>=base && stop<=end) states[p]=FREE;
                    if (pass==1 && start<end && stop>base) states[p]=UNAVAILABLE;
                }
            }
            pos+=size+4;
        }
    }
    return 1;
invalid:
    for (uint32_t p=0;p<LAST;p++) states[p]=UNAVAILABLE;
    return 0;
}
static uint32_t count_state(uint8_t state) {
    uint32_t count=0;
    for (uint32_t p=FIRST;p<LAST;p++) if (states[p]==state) count++;
    return count;
}
static int allocated(uint32_t p) { return p>=FIRST && p<LAST && states[p]==USED; }
static int change_page(uint32_t p,uint32_t op) {
    if (p<FIRST || p>=LAST) return 0; // never index out of bounds
    uint32_t old=states[p];
    uint32_t answer=rattle_transition(p,old,op);
    if (!((op==ALLOC && old==FREE && answer==1) ||
          (op==RELEASE && old==USED && answer==2))) return 0;
    volatile uint32_t *ram=page_words(p);
    for (uint32_t i=0;i<PAGE_SIZE/4;i++) ram[i]=0;
    states[p]=(op==ALLOC)?USED:FREE;
    return 1;
}
static uint32_t alloc_page(void) {
    for (uint32_t p=FIRST;p<LAST;p++) if (states[p]==FREE && change_page(p,ALLOC)) return p;
    return 0;
}
static int free_page(uint32_t p) { return change_page(p,RELEASE); }
// Requires a clean pool. Exercises every usable frame and the failure paths.
static int allocator_test(void) {
    if (count_state(USED)) return 0;
    uint32_t available=count_state(FREE);
    if (available<2) return 0;
    uint32_t first=alloc_page(),second=alloc_page();
    if (!first || !second || first==second || !allocated(first) || !allocated(second)) return 0;
    if (change_page(first,ALLOC) || free_page(0) || free_page(LAST) || free_page(UINT32_MAX)) return 0;
    page_words(first)[0]=0x52415454u; page_words(first)[1023]=0x4c454f53u;
    if (page_words(first)[0]!=0x52415454u || page_words(first)[1023]!=0x4c454f53u ||
        page_words(second)[0]!=0) return 0;
    if (!free_page(first) || free_page(first) || allocated(first)) return 0;
    if (alloc_page()!=first || page_words(first)[0] || page_words(first)[1023]) return 0;
    if (!free_page(first) || !free_page(second)) return 0;
    // Exhaust the actual pool, then release it; each page is visited exactly once.
    for (uint32_t p=FIRST;p<LAST;p++)
        if (states[p]==FREE && !change_page(p,ALLOC)) return 0;
    if (count_state(USED)!=available || count_state(FREE) || alloc_page()!=0) return 0;
    // Check different frame endpoints simultaneously to detect accidental aliasing.
    for (uint32_t p=FIRST;p<LAST;p++) if (states[p]==USED) {
        if (page_words(p)[0] || page_words(p)[1023]) return 0;
        page_words(p)[0]=p^0x52415454u;
        page_words(p)[1023]=p^0x4c454f53u;
    }
    for (uint32_t p=FIRST;p<LAST;p++) if (states[p]==USED) {
        if (page_words(p)[0]!=(p^0x52415454u) ||
            page_words(p)[1023]!=(p^0x4c454f53u)) return 0;
    }
    for (uint32_t p=FIRST;p<LAST;p++)
        if (states[p]==USED && !free_page(p)) return 0;
    return count_state(FREE)==available && count_state(USED)==0;
}
#endif
