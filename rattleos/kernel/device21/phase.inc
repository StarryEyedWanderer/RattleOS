// Same adapter used by the real ATA driver and the native transition tests.
extern uint32_t rattle_device_ata_begin(uint32_t,uint32_t,uint32_t,uint32_t);
extern uint32_t rattle_device_ata_event(uint32_t,uint32_t,uint32_t);
enum { D21_IDLE=0,D21_IDENT=1,D21_READ=2,D21_WRITE=3,D21_READY=4,D21_FLUSH=5 };
enum { D21_READ_WORD=1,D21_WRITE_WORD=2,D21_DATA_DONE=3,D21_FLUSH_DONE=4,D21_FLUSH_BEGIN=5 };
struct d21_ata_state { uint32_t phase,words; };
static int d21_begin(struct d21_ata_state *s,uint32_t identified,uint32_t armed,uint32_t cmd,uint32_t lba) {
    if(s->phase||s->words)return 0;
    uint32_t phase=rattle_device_ata_begin(identified,armed,cmd,lba);
    if(phase<1||phase>3)return 0;
    s->phase=phase;s->words=256;return 1;
}
static int d21_event(struct d21_ata_state *s,uint32_t event) {
    uint32_t a=rattle_device_ata_event(s->phase,s->words,event);
    if(a==1&&s->words&&s->words<=256){s->words--;return 1;}
    if(s->words)return 0;
    if(a==2){s->phase=D21_IDLE;return 1;}
    if(a==3){s->phase=D21_READY;return 1;}
    if(a==4){s->phase=D21_FLUSH;return 1;}
    return 0;
}
static int d21_poison(struct d21_ata_state *s) {
    s->phase=UINT32_MAX;s->words=0;return 0;
}
