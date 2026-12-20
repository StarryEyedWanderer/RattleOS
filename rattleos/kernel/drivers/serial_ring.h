#ifndef SERIAL_RING_H
#define SERIAL_RING_H
#include <stdint.h>
#define RX_SIZE 1024u
struct ring {
    uint32_t head,tail,dropped;
    uint8_t data[RX_SIZE];
};
static inline void rx_push(struct ring *r,uint8_t c) {
    uint32_t next=(r->head+1)&(RX_SIZE-1);
    if(next==r->tail) { if(r->dropped!=UINT32_MAX) r->dropped++; return; }
    r->data[r->head]=c;
    r->head=next;
}
static inline int rx_pop(struct ring *r) {
    if(r->head==r->tail) return -1;
    int c=r->data[r->tail];
    r->tail=(r->tail+1)&(RX_SIZE-1);
    return c;
}
#endif
