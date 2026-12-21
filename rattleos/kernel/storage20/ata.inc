// Minimal polling PIO driver for the dedicated QEMU PIIX IDE disk, LBA28.
// No writes before successful IDENTIFY and exact read-only header observation.
static uint32_t s20_identified,s20_armed;
static inline uint16_t s20_in16(uint16_t p) {
    uint16_t v;__asm__ volatile("inw %1,%0":"=a"(v):"Nd"(p));return v;
}
static inline void s20_out16(uint16_t p,uint16_t v) {
    __asm__ volatile("outw %0,%1"::"a"(v),"Nd"(p));
}
static void s20_delay(void) { for(unsigned i=0;i<4;i++)(void)in8(0x3f6); }
static int s20_wait(int drq) {
    for(uint32_t i=0;i<2000000u;i++) {
        uint8_t s=in8(0x1f7);
        if(!s||s==255)return 0;
        if(s&0x80)continue;
        if(s&0x21)return 0;
        if(drq?(s&8):((s&0x48)==0x40))return 1;
    }
    return 0;
}
static int s20_identify(void) {
    out8(0x3f6,2); // nIEN: polled only, no IDE IRQs
    out8(0x1f6,0xa0);s20_delay();
    if(!s20_wait(0))return 0;
    // IDENTIFY on primary master; no write commands.
    out8(0x1f2,0);out8(0x1f3,0);out8(0x1f4,0);out8(0x1f5,0);
    out8(0x1f7,0xec);s20_delay();
    if(!s20_wait(1)||in8(0x1f4)||in8(0x1f5))return 0;
    uint16_t w49=0,w60=0,w61=0,w83=0;
    for(unsigned i=0;i<256;i++){
        uint16_t w=s20_in16(0x1f0);
        if(i==49)w49=w;
        if(i==60)w60=w;
        if(i==61)w61=w;
        if(i==83)w83=w;
    }
    s20_delay();
    if(!s20_wait(0)||!(w49&0x200)||(((uint32_t)w61<<16)|w60)!=S20_DISK_SECTORS||
       !(w83&0x1000))return 0;
    s20_identified=1;return 1;
}
static int s20_cmd(uint32_t lba,uint8_t cmd) {
    if(!s20_identified||lba>64)return 0;
    out8(0x1f6,0xe0);s20_delay();
    if(!s20_wait(0))return 0;
    out8(0x1f2,1);out8(0x1f3,(uint8_t)lba);out8(0x1f4,0);out8(0x1f5,0);
    out8(0x1f7,cmd);s20_delay();
    return s20_wait(1);
}
static int s20_read(uint32_t lba,uint8_t *p) {
    if(!s20_cmd(lba,0x20))return 0;
    for(unsigned i=0;i<256;i++) {
        uint16_t v=s20_in16(0x1f0);p[i*2]=(uint8_t)v;p[i*2+1]=(uint8_t)(v>>8);
    }
    s20_delay();return s20_wait(0);
}
static int s20_write_flush(uint32_t lba,const uint8_t *p) {
    if(!s20_armed||!lba||lba>64||!s20_cmd(lba,0x30))return 0;
    for(unsigned i=0;i<256;i++)s20_out16(0x1f0,(uint16_t)p[i*2]|(uint16_t)p[i*2+1]<<8);
    s20_delay();if(!s20_wait(0))return 0;
    out8(0x1f7,0xe7);s20_delay(); // FLUSH CACHE
    return s20_wait(0);
}
