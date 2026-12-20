static struct ring rx;
static volatile uint64_t uart_irqs, uart_fallback;
static uint32_t seen_dropped;
// Called only from an interrupt gate (IF cleared). Bound work per IRQ.
static void receive_uart(void) {
    for (unsigned n=0;n<64;n++) {
        uint8_t status=in8(0x3fd);
        if (!(status&1)) break;
        uint8_t c=in8(0x3f8);
        if (status&0x1e) { if(rx.dropped!=UINT32_MAX) rx.dropped++; }
        else rx_push(&rx,c);
    }
}
static int getch(void) {
    for (;;) {
        irq_off();
        // Drop the current input line after an overrun; never execute truncated commands.
        if (rx.dropped!=seen_dropped) {
            seen_dropped=rx.dropped;
            rx.tail=rx.head;
            irq_on(); return -1;
        }
        int c=rx_pop(&rx);
        if(c>=0) { irq_on(); return c; }
        // STI's interrupt shadow makes sleep atomic against an arriving IRQ.
        __asm__ volatile("sti; hlt":::"memory");
    }
}
