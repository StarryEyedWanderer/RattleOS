// Non-effecting negative requests go through exactly the same checked adapters.
static int d21_controls(void) {
    uint8_t v8=0x5a;uint16_t v16=0x5aa5;
    uint64_t denied=__atomic_load_n(&d21_denied,__ATOMIC_RELAXED);
    if(d21_try_r8(D21_UART,0x1f7,&v8)||d21_try_w8(D21_PIC,0x3f8,0)||
       d21_try_r16(D21_UART,0x3f8,&v16)||d21_try_w16(D21_ATA,0x1f7,0)||
       d21_try_w32(D21_ATA,0xf4,0)||d21_try_r8(D21_UART,0x103fd,&v8)||
       d21_try_w8(0,0x80,0)||d21_try_w8(D21_ATA,0x1f1,0)||
       d21_try_w8(D21_PIT,0x41,0)||d21_try_r8(D21_UART,0x3f9,&v8)||
       v8!=0x5a||v16!=0x5aa5||__atomic_load_n(&d21_denied,__ATOMIC_RELAXED)!=denied+10)return 0;
    struct d21_ata_state s={0,0};
    // Actual state adapter, synthetic observations only; no device commands.
    if(d21_begin(&s,0,0,0x30,1)||d21_begin(&s,1,1,0x30,0)||
       d21_begin(&s,1,1,0x30,65)||d21_begin(&s,1,0,0x30,1)||
       d21_begin(&s,1,1,0xe7,1)||!d21_begin(&s,1,1,0x30,1))return 0;
    if(d21_begin(&s,1,1,0x20,1)||d21_event(&s,D21_READ_WORD)||
       d21_event(&s,D21_DATA_DONE)||d21_event(&s,D21_FLUSH_BEGIN)||s.words!=256)return 0;
    for(unsigned i=0;i<256;i++)if(!d21_event(&s,D21_WRITE_WORD)||s.words!=255-i)return 0;
    if(d21_event(&s,D21_WRITE_WORD)||d21_event(&s,D21_FLUSH_BEGIN)||
       !d21_event(&s,D21_DATA_DONE)||s.phase!=D21_READY||
       d21_event(&s,D21_FLUSH_DONE)||!d21_event(&s,D21_FLUSH_BEGIN)||
       s.phase!=D21_FLUSH||d21_event(&s,D21_FLUSH_BEGIN)||
       !d21_event(&s,D21_FLUSH_DONE)||s.phase||s.words)return 0;
    d21_poison(&s);
    if(d21_begin(&s,1,1,0x20,1)||d21_event(&s,D21_FLUSH_DONE))return 0;
    return 1;
}
