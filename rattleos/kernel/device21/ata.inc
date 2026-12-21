// Same single-sector PIIX polling device; now all port effects and
// command/word/flush transitions are gated before execution.
#include "device21/phase.inc"
static struct d21_ata_state d21_disk;
static uint32_t s20_identified,s20_armed;
static uint64_t d21_disk_commands,d21_disk_reads,d21_disk_writes,d21_disk_flushes;
static void s20_delay(void) {
    for(unsigned i=0;i<4;i++)(void)d21_read8(D21_ATA,0x3f6);
}
static int s20_wait(int drq) {
    for(uint32_t left=2000000;left;left=rattle_irq_budget_after(left)) {
        uint8_t s=d21_read8(D21_ATA,0x1f7);
        if(!s||s==255)return 0;
        if(s&0x80)continue;
        if(s&0x21)return 0;
        if(drq?(s&8):((s&0x48)==0x40))return 1;
    }
    return 0;
}
static int d21_ata_read_word(uint16_t *word) {
    if(!d21_event(&d21_disk,D21_READ_WORD))return d21_poison(&d21_disk);
    *word=d21_read16(D21_ATA,0x1f0);d21_disk_reads++;return 1;
}
static int d21_ata_write_word(uint16_t word) {
    if(!d21_event(&d21_disk,D21_WRITE_WORD))return d21_poison(&d21_disk);
    d21_write16(D21_ATA,0x1f0,word);d21_disk_writes++;return 1;
}
static int s20_identify(void) {
    if(!d21_begin(&d21_disk,s20_identified,s20_armed,0xec,0))return 0;
    d21_write8(D21_ATA,0x3f6,2);
    d21_write8(D21_ATA,0x1f6,0xa0);s20_delay();
    if(!s20_wait(0))return d21_poison(&d21_disk);
    d21_write8(D21_ATA,0x1f2,0);d21_write8(D21_ATA,0x1f3,0);
    d21_write8(D21_ATA,0x1f4,0);d21_write8(D21_ATA,0x1f5,0);
    d21_write8(D21_ATA,0x1f7,0xec);d21_disk_commands++;s20_delay();
    if(!s20_wait(1)||d21_read8(D21_ATA,0x1f4)||d21_read8(D21_ATA,0x1f5))return d21_poison(&d21_disk);
    uint16_t w49=0,w60=0,w61=0,w83=0;
    for(unsigned i=0;i<256;i++) {
        uint16_t w;if(!d21_ata_read_word(&w))return 0;
        if(i==49)w49=w;
        if(i==60)w60=w;
        if(i==61)w61=w;
        if(i==83)w83=w;
    }
    s20_delay();
    if(!s20_wait(0)||!d21_event(&d21_disk,D21_DATA_DONE)||!(w49&0x200)||
        (((uint32_t)w61<<16)|w60)!=S20_DISK_SECTORS||!(w83&0x1000))return d21_poison(&d21_disk);
    s20_identified=1;return 1;
}
static int s20_cmd(uint32_t lba,uint8_t cmd) {
    if(!d21_begin(&d21_disk,s20_identified,s20_armed,cmd,lba))return 0;
    d21_write8(D21_ATA,0x1f6,0xe0);s20_delay();
    if(!s20_wait(0))return d21_poison(&d21_disk);
    d21_write8(D21_ATA,0x1f2,1);d21_write8(D21_ATA,0x1f3,(uint8_t)lba);
    d21_write8(D21_ATA,0x1f4,0);d21_write8(D21_ATA,0x1f5,0);
    d21_write8(D21_ATA,0x1f7,cmd);d21_disk_commands++;s20_delay();
    if(!s20_wait(1))return d21_poison(&d21_disk);
    return 1;
}
static int s20_read(uint32_t lba,uint8_t *p) {
    if(!s20_cmd(lba,0x20))return 0;
    for(unsigned i=0;i<256;i++) {
        uint16_t v;if(!d21_ata_read_word(&v))return 0;
        p[i*2]=(uint8_t)v;p[i*2+1]=(uint8_t)(v>>8);
    }
    s20_delay();
    if(!s20_wait(0)||!d21_event(&d21_disk,D21_DATA_DONE))return d21_poison(&d21_disk);
    return 1;
}
static int s20_write_flush(uint32_t lba,const uint8_t *p) {
    if(!s20_cmd(lba,0x30))return 0;
    for(unsigned i=0;i<256;i++)
        if(!d21_ata_write_word((uint16_t)p[i*2]|(uint16_t)p[i*2+1]<<8))return 0;
    s20_delay();
    if(!s20_wait(0)||!d21_event(&d21_disk,D21_DATA_DONE)||
       !d21_event(&d21_disk,D21_FLUSH_BEGIN))return d21_poison(&d21_disk);
    d21_write8(D21_ATA,0x1f7,0xe7);d21_disk_commands++;s20_delay();
    if(!s20_wait(0)||!d21_event(&d21_disk,D21_FLUSH_DONE))return d21_poison(&d21_disk);
    d21_disk_flushes++;return 1;
}
