#include "device21/controls.inc"
static int d21_disk_clean(void) {
    return d21_disk.phase==0&&d21_disk.words==0&&s20_identified==1&&s20_armed==1&&
        d21_disk_reads&&d21_disk_writes&&d21_disk_flushes&&
        d21_disk_reads%256==0&&d21_disk_writes%256==0&&
        d21_disk_writes/256==d21_disk_flushes&&
        d21_disk_commands==d21_disk_reads/256+d21_disk_writes/256+d21_disk_flushes;
}
static void d21_stats(void) {
    print("Device21 port grants: UART=");dec(__atomic_load_n(&d21_allowed[D21_UART],__ATOMIC_RELAXED));
    print(" PIC=");dec(__atomic_load_n(&d21_allowed[D21_PIC],__ATOMIC_RELAXED));
    print(" PIT=");dec(__atomic_load_n(&d21_allowed[D21_PIT],__ATOMIC_RELAXED));
    print(" ATA=");dec(__atomic_load_n(&d21_allowed[D21_ATA],__ATOMIC_RELAXED));
    print(" delay=");dec(__atomic_load_n(&d21_allowed[D21_DELAY],__ATOMIC_RELAXED));
    print(" exit=");dec(__atomic_load_n(&d21_allowed[D21_EXIT],__ATOMIC_RELAXED));
    print(" | denied=");dec(__atomic_load_n(&d21_denied,__ATOMIC_RELAXED));put('\n');
    print("ATA phase=");dec(d21_disk.phase);print(" words left=");dec(d21_disk.words);
    print(" commands=");dec(d21_disk_commands);print(" read words=");dec(d21_disk_reads);
    print(" write words=");dec(d21_disk_writes);print(" flushes=");dec(d21_disk_flushes);put('\n');
}
static void d21_test(int repeat_io) {
    if(!d21_controls())fail("Device21 gate/phase negative controls");
    print("[PASS] Device21: ten invalid port/capability/width requests denied before I/O; exact 256-word transfer and flush protocol\n");
    if(repeat_io&&!s20_test())fail("Device21 actual ATA regression");
    if(!d21_disk_clean())fail("Device21 actual ATA accounting");
    print("[PASS] Actual ATA command/word/flush accounting; idle, no unfinished device grant\n");
}
