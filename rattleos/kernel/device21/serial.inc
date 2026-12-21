static void uart_init(void) {
    d21_write8(D21_UART,0x3f9,0);d21_write8(D21_UART,0x3fb,0x80);
    d21_write8(D21_UART,0x3f8,1);d21_write8(D21_UART,0x3f9,0);
    d21_write8(D21_UART,0x3fb,3);d21_write8(D21_UART,0x3fa,0x07);
    d21_write8(D21_UART,0x3fc,0x0b);
}
static void put_raw(char c) {
    // Exact shared saturating Rattle debit; bounded status observations.
    uint32_t left=2000000;
    while(left) {
        left=rattle_irq_budget_after(left);
        if(d21_read8(D21_UART,0x3fd)&0x20) {
            d21_write8(D21_UART,0x3f8,(uint8_t)c);return;
        }
        __asm__ volatile("pause");
    }
    d21_abort();
}
static void put(char c) {if(c=='\n')put_raw('\r');put_raw(c);}
static void print(const char *s) {while(*s)put(*s++);}
