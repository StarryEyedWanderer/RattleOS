// Exercise the real device21 ATA adapter with a bounded, deterministic
// mock of the legacy hardware register ports. No host port I/O is performed.
#include <stdint.h>
#include <stddef.h>
#define S20_DISK_SECTORS 2048u
#include "device21/io.inc"
#include "device21/ata.inc"
static uint8_t disk[65][512];
static uint32_t mock_mode,mock_pos,mock_lba,mock_count,mock_drive;
static uint32_t mock_fail_flush,mock_error,mock_busy,mock_bad,mock_exits;
static uint64_t mock_effects,mock_status_reads,mock_commands,mock_flushes;
static uint8_t mock_status(void) {
    if(mock_busy)return 0x80;
    if(mock_error)return 0x41;
    return mock_mode?0x48:0x40;
}
uint8_t d21_raw_in8(uint16_t p) {
    mock_effects++;
    if(p==0x1f7){mock_status_reads++;return mock_status();}
    if(p==0x3f6)return mock_status();
    if(p==0x1f4||p==0x1f5)return 0;
    mock_bad=1;return 0;
}
void d21_raw_out8(uint16_t p,uint8_t v) {
    mock_effects++;
    switch(p){
    case 0x3f6:if(v!=2)mock_bad=1;return;
    case 0x1f6:mock_drive=v;return;
    case 0x1f2:mock_count=v;return;
    case 0x1f3:mock_lba=v;return;
    case 0x1f4:case 0x1f5:if(v)mock_bad=1;return;
    case 0x1f7:
        mock_commands++;
        if(mock_mode||mock_busy||mock_error){mock_bad=1;return;}
        mock_pos=0;
        if(v==0xec&&mock_drive==0xa0&&mock_count==0&&mock_lba==0)mock_mode=1;
        else if(v==0x20&&mock_drive==0xe0&&mock_count==1&&mock_lba<=64)mock_mode=2;
        else if(v==0x30&&mock_drive==0xe0&&mock_count==1&&mock_lba>0&&mock_lba<=64)mock_mode=3;
        else if(v==0xe7&&mock_drive==0xe0&&mock_lba>0&&mock_lba<=64){
            mock_flushes++;if(mock_fail_flush)mock_error=1;
        } else mock_bad=1;
        return;
    default:mock_bad=1;return;
    }
}
uint16_t d21_raw_in16(uint16_t p) {
    mock_effects++;
    if(p!=0x1f0||(mock_mode!=1&&mock_mode!=2)||mock_pos>=256){mock_bad=1;return 0;}
    uint16_t w=0;
    if(mock_mode==1){
        if(mock_pos==49)w=0x200;
        if(mock_pos==60)w=S20_DISK_SECTORS;
        if(mock_pos==83)w=0x1000;
    } else w=(uint16_t)disk[mock_lba][mock_pos*2]|(uint16_t)disk[mock_lba][mock_pos*2+1]<<8;
    if(++mock_pos==256)mock_mode=0;
    return w;
}
void d21_raw_out16(uint16_t p,uint16_t v) {
    mock_effects++;
    if(p!=0x1f0||mock_mode!=3||mock_pos>=256||!mock_lba||mock_lba>64){mock_bad=1;return;}
    disk[mock_lba][mock_pos*2]=(uint8_t)v;disk[mock_lba][mock_pos*2+1]=(uint8_t)(v>>8);
    if(++mock_pos==256)mock_mode=0;
}
void d21_raw_out32(uint16_t p,uint32_t v) {
    mock_effects++;if(p!=0xf4||v!=0x10)mock_bad=1;mock_exits++;
}
static void reset(void) {
    mock_mode=mock_pos=mock_lba=mock_count=mock_drive=0;
    mock_fail_flush=mock_error=mock_busy=mock_bad=mock_exits=0;
    mock_effects=mock_status_reads=mock_commands=mock_flushes=0;
    d21_disk.phase=d21_disk.words=s20_identified=s20_armed=0;
    d21_disk_commands=d21_disk_reads=d21_disk_writes=d21_disk_flushes=0;
}
int main(void) {
    uint8_t src[512],dst[512];
    for(unsigned i=0;i<512;i++)src[i]=(uint8_t)(i*37u+5);
    reset();
    if(s20_read(0,dst)||s20_write_flush(1,src)||mock_effects)return 1;
    if(!s20_identify()||s20_identified!=1||d21_disk.phase||d21_disk_reads!=256||mock_bad)return 2;
    uint64_t before=mock_effects;
    if(s20_write_flush(1,src)||s20_read(65,dst)||s20_identify()||mock_effects!=before)return 3;
    s20_armed=1;
    if(s20_write_flush(0,src)||s20_write_flush(65,src)||mock_effects!=before)return 4;
    if(!s20_read(0,dst)||!s20_write_flush(64,src)||!s20_read(64,dst)||mock_bad)return 5;
    for(unsigned i=0;i<512;i++)if(src[i]!=dst[i])return 6;
    if(d21_disk.phase||d21_disk.words||d21_disk_commands!=5||d21_disk_reads!=768||
       d21_disk_writes!=256||d21_disk_flushes!=1||mock_commands!=5||mock_flushes!=1)return 7;
    // Failed flush leaves the transfer poisoned, no later command or result.
    mock_fail_flush=1;
    if(s20_write_flush(1,src)||d21_disk.phase!=UINT32_MAX||d21_disk_flushes!=1||mock_bad)return 8;
    before=mock_effects;
    if(s20_read(1,dst)||s20_write_flush(1,src)||mock_effects!=before)return 9;
    reset();
    if(!s20_identify())return 10;
    mock_busy=1;before=mock_status_reads;
    if(s20_read(1,dst)||mock_status_reads!=before+2000000||d21_disk.phase!=UINT32_MAX||mock_bad)return 11;
    before=mock_effects;
    if(s20_read(1,dst)||mock_effects!=before)return 12;
    // Mock the checked normal exit, keeping the complete I/O adapter in test.
    d21_exit(0x10);
    if(mock_bad||mock_exits!=1)return 13;
    return 0;
}
