static void io_wait(void) { out8(0x80,0); }
static void pic_write(uint16_t port,uint8_t n) { out8(port,n); io_wait(); }
static void drivers_init(void) {
    // 8259 PIC remap: hardware IRQs no longer overlap CPU exceptions.
    pic_write(0x20,0x11); pic_write(0xa0,0x11);
    pic_write(0x21,0x20); pic_write(0xa1,0x28);
    pic_write(0x21,0x04); pic_write(0xa1,0x02);
    pic_write(0x21,0x01); pic_write(0xa1,0x01);
    pic_write(0x21,0xff); pic_write(0xa1,0xff);
    // PIT channel zero mode 2: 1193182 / 11932 ~= 100 Hz.
    out8(0x43,0x34);
    out8(0x40,(uint8_t)11932); out8(0x40,(uint8_t)(11932>>8));
    // COM1 receive data interrupts; OUT2 is already set.
    out8(0x3f9,1);
    out8(0x21,0xee); // allow IRQ0 and IRQ4 only
}
