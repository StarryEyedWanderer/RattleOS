#include <stdint.h>
#include <stddef.h>
#include "storage20/store.inc"
static uint8_t disk[65][S20_SECTOR];
static uint32_t writes,last_write,cut=512,lose_confirmation,fail_read_at=UINT32_MAX;
static int s20_read(uint32_t lba,uint8_t *p) {
    if(lba>64||lba==fail_read_at)return 0;
    for(unsigned i=0;i<S20_SECTOR;i++)p[i]=disk[lba][i];
    return 1;
}
static int s20_write_flush(uint32_t lba,const uint8_t *p) {
    if(!lba||lba>64)return 0;
    writes++;last_write=lba;
    for(uint32_t i=0;i<cut;i++)disk[lba][i]=p[i];
    if(lose_confirmation==2)fail_read_at=lba;
    return cut==512&&lose_confirmation!=1;
}
static void reset(void) {
    for(unsigned i=0;i<65;i++)s20_zero(disk[i],S20_SECTOR);
    for(unsigned i=0;i<sizeof s20_header_magic-1;i++)disk[0][i]=s20_header_magic[i];
    writes=0;last_write=0;cut=512;lose_confirmation=0;fail_read_at=UINT32_MAX;
}
static uint32_t expected_recover(uint32_t a,uint32_t b) {
    if(!a)return b?2:0;
    if(!b||(a==1&&b==1))return 1;
    if((uint64_t)a==(uint64_t)b+1)return 1;
    if((uint64_t)b==(uint64_t)a+1)return 2;
    return 0;
}
static uint32_t expected_version(uint32_t v,uint32_t k,uint32_t n) {
    return v&&v<UINT32_MAX&&((k==0&&!n)||(k==1&&n&&n<=64))?v+1:0;
}
static int policy_tests(void) {
    for(uint32_t a=0;a<=256;a++)for(uint32_t b=0;b<=256;b++)
        if(rattle_store_recover(a,b)!=expected_recover(a,b))return 0;
    const uint32_t edge[]={0,1,2,3,31,32,63,64,65,UINT32_MAX-2,UINT32_MAX-1,UINT32_MAX};
    for(unsigned i=0;i<12;i++)for(unsigned j=0;j<12;j++){
        uint32_t a=edge[i],b=edge[j];
        if(rattle_store_recover(a,b)!=expected_recover(a,b))return 0;
        if(rattle_store_slot_sector(a,b)!=(a<32&&b<2?1+2*a+b:0))return 0;
        for(unsigned k=0;k<12;k++)
            if(rattle_store_next_version(a,b,edge[k])!=expected_version(a,b,edge[k]))return 0;
    }
    for(uint32_t a=0;a<=256;a++)for(uint32_t b=0;b<=3;b++)for(uint32_t n=0;n<=128;n++)
        if(rattle_store_next_version(a,b,n)!=expected_version(a,b,n))return 0;
    for(uint32_t s=0;s<=256;s++)for(uint32_t b=0;b<=16;b++)
        if(rattle_store_slot_sector(s,b)!=(s<32&&b<2?1+2*s+b:0))return 0;
    return 1;
}
// Power-loss model: every prefix of target sector persists, active unchanged.
// After restart, actual decoder/selection must recover the exact old or new state.
static int crash_tests(void) {
    const uint8_t old[]="old",new[]="new";
    for(unsigned scenario=0;scenario<4;scenario++)for(uint32_t prefix=0;prefix<=512;prefix++){
        reset();
        if(scenario&&s20_change(1,1,old,3)!=S20_OK)return 0;
        if(scenario==3&&s20_change(1,0,0,0)!=S20_OK)return 0;
        struct s20_pair before,p;
        if(s20_load(1,&before)!=S20_OK)return 0;
        uint32_t bank=before.chosen-1,active=rattle_store_slot_sector(1,bank);
        uint32_t target=rattle_store_slot_sector(1,1-bank),v=before.v[bank]+1;
        uint32_t kind=scenario==2?0:1,len=kind?3:0;
        uint8_t frame[S20_SECTOR];s20_encode(frame,1,v,kind,new,len);
        cut=prefix;lose_confirmation=1;
        uint32_t prev=writes;
        if(s20_change(1,kind,new,len)!=S20_UNCERTAIN||writes!=prev+1||last_write!=target||
           !s20_equal(disk[active],before.data[bank],S20_SECTOR))return 0;
        cut=512;lose_confirmation=0;
        if(!s20_mount()||s20_load(1,&p)!=S20_OK)return 0;
        // New state is acceptable only if exact canonical new record survived.
        if(s20_equal(disk[target],frame,S20_SECTOR)){
            if(p.chosen!=2-bank||p.v[p.chosen-1]!=v||s20_length(&p)!=len)return 0;
        } else {
            if(p.chosen!=bank+1||!s20_equal(p.data[bank],before.data[bank],S20_SECTOR))return 0;
        }
    }
    return 1;
}
static int negative_tests(void) {
    const uint8_t old[]="old",new[]="new";
    reset();if(!s20_mount())return 0;
    disk[0][0]^=1;if(s20_mount())return 0;disk[0][0]^=1;
    if(s20_change(32,1,old,3)!=S20_DENY||s20_change(1,1,old,65)!=S20_DENY||
       s20_change(1,0,old,1)!=S20_DENY||s20_change(1,2,old,3)!=S20_DENY||writes)return 0;
    fail_read_at=3;if(s20_change(1,1,old,3)!=S20_IO||writes)return 0;
    fail_read_at=UINT32_MAX;
    if(s20_change(1,1,old,3)!=S20_OK||!s20_mount())return 0;
    struct s20_pair p;
    if(s20_load(1,&p)!=S20_OK||s20_length(&p)!=3)return 0;
    // CRC, wrong slot, noncanonical padding, equal and nonadjacent generation.
    uint32_t active=p.chosen-1,la=rattle_store_slot_sector(1,active),lb=rattle_store_slot_sector(1,1-active);
    disk[la][24]^=1;if(s20_decode(1,disk[la]))return 0;disk[la][24]^=1;
    s20_encode(disk[lb],2,3,1,new,3);if(s20_decode(1,disk[lb]))return 0;
    s20_encode(disk[lb],1,3,1,new,3);disk[lb][100]=1;s20_put32(disk[lb]+508,s20_crc(disk[lb],508));
    if(s20_decode(1,disk[lb]))return 0;
    s20_encode(disk[lb],1,p.v[active],1,new,3);if(s20_load(1,&p)!=S20_CORRUPT)return 0;
    s20_encode(disk[lb],1,9,1,new,3);if(s20_load(1,&p)!=S20_CORRUPT)return 0;
    disk[la][0]^=1;disk[lb][0]^=1;if(s20_load(1,&p)!=S20_CORRUPT||s20_mount())return 0;
    s20_encode(disk[la],1,UINT32_MAX,1,old,3);s20_encode(disk[lb],1,UINT32_MAX-1,1,new,3);
    uint32_t prev=writes;if(s20_change(1,1,new,3)!=S20_DENY||writes!=prev)return 0;
    // A successful flush followed by failed readback must never report success.
    reset();lose_confirmation=2;if(s20_change(1,1,new,3)!=S20_UNCERTAIN)return 0;
    fail_read_at=UINT32_MAX;lose_confirmation=0;
    if(s20_load(1,&p)!=S20_OK||s20_length(&p)!=3||!s20_equal(p.data[p.chosen-1]+24,new,3))return 0;
    // Distinct slots and last-sector capacity guard.
    if(s20_change(31,1,old,3)!=S20_OK||last_write!=64||
       s20_change(31,0,0,0)!=S20_OK||last_write!=63||
       s20_load(1,&p)!=S20_OK||!s20_equal(p.data[p.chosen-1]+24,new,3))return 0;
    return 1;
}
int main(void) {
    if(!policy_tests())return 1;
    if(!crash_tests())return 2;
    if(!negative_tests())return 3;
    return 0;
}
