static void uart_init(void) {
    out8(0x3f9,0); out8(0x3fb,0x80); out8(0x3f8,1); out8(0x3f9,0);
    out8(0x3fb,3); out8(0x3fa,0x07); out8(0x3fc,0x0b);
}
static void put_raw(char c) {
    while (!(in8(0x3fd)&0x20)) __asm__ volatile("pause");
    out8(0x3f8,(uint8_t)c);
}
static void put(char c) { if (c=='\n') put_raw('\r'); put_raw(c); }
static void print(const char *s) { while (*s) put(*s++); }
