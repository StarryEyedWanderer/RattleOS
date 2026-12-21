#include "device21/gate.inc"
extern uint32_t rattle_irq_budget_after(uint32_t);
__attribute__((noreturn)) static void d21_abort(void) {
    __asm__ volatile("cli":::"memory");
    // Avoid a recursive serial diagnostic when a port or TX poll fails.
    (void)d21_try_w32(D21_EXIT,0xf4,0x11);
    for(;;)__asm__ volatile("hlt");
}
static uint8_t d21_read8(uint32_t dev,uint32_t port) {
    uint8_t v;if(!d21_try_r8(dev,port,&v))d21_abort();return v;
}
static void d21_write8(uint32_t dev,uint32_t port,uint8_t v) {
    if(!d21_try_w8(dev,port,v))d21_abort();
}
static uint16_t d21_read16(uint32_t dev,uint32_t port) {
    uint16_t v;if(!d21_try_r16(dev,port,&v))d21_abort();return v;
}
static void d21_write16(uint32_t dev,uint32_t port,uint16_t v) {
    if(!d21_try_w16(dev,port,v))d21_abort();
}
static void d21_exit(uint32_t code) {
    if(!d21_try_w32(D21_EXIT,0xf4,code))d21_abort();
}
