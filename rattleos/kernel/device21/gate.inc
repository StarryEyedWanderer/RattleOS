// Explicit device capability per call site. The raw functions alone contain
// machine IN/OUT instructions; they are linked in a separate audited object.
enum { D21_UART=1,D21_PIC=2,D21_PIT=3,D21_ATA=4,D21_DELAY=5,D21_EXIT=6 };
enum { D21_R8=1,D21_W8=2,D21_R16=3,D21_W16=4,D21_W32=5 };
extern uint32_t rattle_device_port_allowed(uint32_t,uint32_t,uint32_t);
extern uint8_t d21_raw_in8(uint16_t);
extern uint16_t d21_raw_in16(uint16_t);
extern void d21_raw_out8(uint16_t,uint8_t);
extern void d21_raw_out16(uint16_t,uint16_t);
extern void d21_raw_out32(uint16_t,uint32_t);
static uint64_t d21_allowed[7],d21_denied;
static int d21_check(uint32_t dev,uint32_t port,uint32_t op) {
    if(rattle_device_port_allowed(dev,port,op)!=1||dev<1||dev>6||port>65535) {
        __atomic_fetch_add(&d21_denied,1,__ATOMIC_RELAXED);return 0;
    }
    __atomic_fetch_add(&d21_allowed[dev],1,__ATOMIC_RELAXED);return 1;
}
static int d21_try_r8(uint32_t dev,uint32_t port,uint8_t *v) {
    if(!d21_check(dev,port,D21_R8))return 0;
    *v=d21_raw_in8((uint16_t)port);return 1;
}
static int d21_try_w8(uint32_t dev,uint32_t port,uint8_t v) {
    if(!d21_check(dev,port,D21_W8))return 0;
    d21_raw_out8((uint16_t)port,v);return 1;
}
static int d21_try_r16(uint32_t dev,uint32_t port,uint16_t *v) {
    if(!d21_check(dev,port,D21_R16))return 0;
    *v=d21_raw_in16((uint16_t)port);return 1;
}
static int d21_try_w16(uint32_t dev,uint32_t port,uint16_t v) {
    if(!d21_check(dev,port,D21_W16))return 0;
    d21_raw_out16((uint16_t)port,v);return 1;
}
static int d21_try_w32(uint32_t dev,uint32_t port,uint32_t v) {
    if(!d21_check(dev,port,D21_W32))return 0;
    d21_raw_out32((uint16_t)port,v);return 1;
}
