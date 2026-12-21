#include "storage20/store.inc"
#include "storage20/ata.inc"
static int s20_test(void) {
    // Slot zero is dedicated to conformance, not accessible to user commands.
    const uint8_t a[]="old",b[]="new";
    struct s20_pair p;
    if(s20_change(0,1,a,3)!=S20_OK||s20_load(0,&p)!=S20_OK||
       s20_length(&p)!=3||!s20_equal(p.data[p.chosen-1]+24,a,3))return 0;
    uint32_t selected=p.chosen-1,lba=rattle_store_slot_sector(0,1-selected);
    uint8_t damaged[S20_SECTOR];
    s20_zero(damaged,sizeof damaged);damaged[0]=0xff; // invalid inactive copy, not a crash simulation
    if(!s20_write_flush(lba,damaged)||s20_load(0,&p)!=S20_OK||p.chosen!=selected+1||
       s20_length(&p)!=3||!s20_equal(p.data[selected]+24,a,3))return 0;
    if(s20_change(0,1,b,3)!=S20_OK||s20_load(0,&p)!=S20_OK||
       s20_length(&p)!=3||!s20_equal(p.data[p.chosen-1]+24,b,3))return 0;
    if(s20_change(0,0,0,0)!=S20_OK||s20_load(0,&p)!=S20_OK||s20_length(&p))return 0;
    if(s20_change(32,1,a,3)!=S20_DENY||s20_change(0,1,a,65)!=S20_DENY)return 0;
    print("[PASS] Real IDE write/flush/readback, corrupt inactive-copy recovery, replacement and tombstone\n");
    return 1;
}
static void s20_status(int r) {
    if(r==S20_OK)print("[COMMIT] Flushed and exact readback verified\n");
    else if(r==S20_UNCERTAIN)print("[UNCERTAIN] Write may have committed; inspect slot before retrying\n");
    else if(r==S20_CORRUPT)print("[DENY] Ambiguous or unrecoverable record pair\n");
    else if(r==S20_IO)print("[DENY] Disk read failed\n");
    else print("[DENY] Invalid slot, length, request or generation exhausted\n");
}
static int s20_stats(void) {
    uint32_t used=0,bytes=0,degraded=0;
    struct s20_pair p;
    for(uint32_t slot=1;slot<S20_SLOTS;slot++){
        if(s20_load(slot,&p)!=S20_OK){print("[DENY] Storage scan failed\n");return 0;}
        uint32_t n=s20_length(&p);
        if(n){used++;bytes+=n;}
        if(!p.v[0]||!p.v[1])degraded++;
    }
    print("RFS-20 records: ");dec(used);print(" / 31 | bytes=");dec(bytes);
    print(" / 1984 | degraded pairs=");dec(degraded);put('\n');return 1;
}
static void s20_boot(void) {
    if(!s20_identify()||!s20_mount())fail("RFS-20 dedicated disk identification/mount");
    s20_armed=1;
    print("[PASS] Identified 1MiB IDE disk; exact RFS-20 header and all 32 record pairs\n");
    if(!s20_test()||!s20_stats())fail("RFS-20 disk conformance");
}
static int s20_shell(unsigned n,char **a) {
    if(n==1&&eq(a[0],"fsstat")){s20_stats();return 1;}
    if(n==1&&eq(a[0],"fstest")){if(!s20_test())fail("RFS-20 disk conformance");return 1;}
    if(!eq(a[0],"fsget")&&!eq(a[0],"fsput")&&!eq(a[0],"fsdel"))return 0;
    uint32_t slot;
    if(n<2||!number(a[1],&slot)||!slot||slot>=S20_SLOTS) {
        print("[DENY] User slots 1..31\n");return 1;
    }
    if(n==2&&eq(a[0],"fsget")){
        struct s20_pair p;int r=s20_load(slot,&p);
        if(r!=S20_OK){s20_status(r);return 1;}
        uint32_t len=s20_length(&p);
        if(!len)print("[EMPTY]\n");
        else {print("data=");for(uint32_t i=0;i<len;i++)put((char)p.data[p.chosen-1][24+i]);put('\n');}
        print("generation=");dec(p.v[p.chosen-1]-1);put('\n');
    } else if(n==3&&eq(a[0],"fsput")){
        uint32_t len=0;while(a[2][len]&&len<=64)len++;
        s20_status(s20_change(slot,1,(const uint8_t *)a[2],len));
    } else if(n==2&&eq(a[0],"fsdel"))s20_status(s20_change(slot,0,0,0));
    else print("[DENY] fsget SLOT | fsput SLOT TOKEN | fsdel SLOT\n");
    return 1;
}
