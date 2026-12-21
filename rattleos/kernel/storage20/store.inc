// RFS-20 restricted record store. Pure format and transaction adapter.
// I/O functions supplied by the disk adapter (or native fault-injection mock).
#define S20_SLOTS 32u
#define S20_PAYLOAD 64u
#define S20_SECTOR 512u
#define S20_DISK_SECTORS 2048u
enum { S20_DENY=0,S20_OK=1,S20_IO=-1,S20_CORRUPT=-2,S20_UNCERTAIN=-3 };
extern uint32_t rattle_store_recover(uint32_t,uint32_t);
extern uint32_t rattle_store_slot_sector(uint32_t,uint32_t);
extern uint32_t rattle_store_next_version(uint32_t,uint32_t,uint32_t);
static int s20_read(uint32_t,uint8_t *);
static int s20_write_flush(uint32_t,const uint8_t *);
static const uint8_t s20_header_magic[]="RATTLEOS-RFS20-v1";
static const uint8_t s20_record_magic[]="RFS20REC";
static int s20_equal(const uint8_t *a,const uint8_t *b,size_t n) {
    for(size_t i=0;i<n;i++)if(a[i]!=b[i])return 0;
    return 1;
}
static void s20_zero(uint8_t *a,size_t n) { for(size_t i=0;i<n;i++)a[i]=0; }
static uint32_t s20_get32(const uint8_t *p) {
    return (uint32_t)p[0]|(uint32_t)p[1]<<8|(uint32_t)p[2]<<16|(uint32_t)p[3]<<24;
}
static void s20_put32(uint8_t *p,uint32_t v) {
    for(unsigned i=0;i<4;i++)p[i]=(uint8_t)(v>>(8*i));
}
static uint32_t s20_crc(const uint8_t *p,size_t n) {
    uint32_t c=UINT32_MAX;
    for(size_t i=0;i<n;i++) {
        c^=p[i];
        for(unsigned j=0;j<8;j++)c=(c>>1)^(0xedb88320u & (0u-(c&1u)));
    }
    return ~c;
}
static int s20_header_ok(const uint8_t *p) {
    if(!s20_equal(p,s20_header_magic,sizeof s20_header_magic-1))return 0;
    for(size_t i=sizeof s20_header_magic-1;i<S20_SECTOR;i++)if(p[i])return 0;
    return 1;
}
static int s20_printable(const uint8_t *p,uint32_t n) {
    for(uint32_t i=0;i<n;i++)if(p[i]<33||p[i]>126)return 0;
    return 1;
}
// Invalid=0, all-zero blank=1, valid committed record >=2.
static uint32_t s20_decode(uint32_t slot,const uint8_t *p) {
    uint32_t any=0;
    for(unsigned i=0;i<S20_SECTOR;i++)any|=p[i];
    if(!any)return 1;
    if(slot>=S20_SLOTS||!s20_equal(p,s20_record_magic,8)||s20_get32(p+8)!=slot)return 0;
    uint32_t v=s20_get32(p+12),kind=s20_get32(p+16),len=s20_get32(p+20);
    if(v<2||rattle_store_next_version(1,kind,len)!=2||!s20_printable(p+24,len))return 0;
    for(uint32_t i=24+len;i<508;i++)if(p[i])return 0;
    return s20_crc(p,508)==s20_get32(p+508)?v:0;
}
static void s20_encode(uint8_t *p,uint32_t slot,uint32_t version,uint32_t kind,
                       const uint8_t *payload,uint32_t len) {
    s20_zero(p,S20_SECTOR);
    for(unsigned i=0;i<8;i++)p[i]=s20_record_magic[i];
    s20_put32(p+8,slot);s20_put32(p+12,version);
    s20_put32(p+16,kind);s20_put32(p+20,len);
    for(uint32_t i=0;i<len;i++)p[24+i]=payload[i];
    s20_put32(p+508,s20_crc(p,508));
}
struct s20_pair { uint8_t data[2][S20_SECTOR]; uint32_t v[2],chosen; };
static int s20_load(uint32_t slot,struct s20_pair *p) {
    if(slot>=S20_SLOTS)return S20_DENY;
    for(uint32_t bank=0;bank<2;bank++) {
        uint32_t lba=rattle_store_slot_sector(slot,bank);
        if(!lba||lba>64)return S20_DENY;
        if(!s20_read(lba,p->data[bank]))return S20_IO;
        p->v[bank]=s20_decode(slot,p->data[bank]);
    }
    p->chosen=rattle_store_recover(p->v[0],p->v[1]);
    if(p->chosen<1||p->chosen>2||!p->v[p->chosen-1])return S20_CORRUPT;
    return S20_OK;
}
static uint32_t s20_length(const struct s20_pair *p) {
    uint32_t bank=p->chosen-1;
    return p->v[bank]==1?0:s20_get32(p->data[bank]+20);
}
static int s20_change(uint32_t slot,uint32_t kind,const uint8_t *payload,uint32_t len) {
    // Deny invalid request before any disk I/O.
    if(slot>=S20_SLOTS||!rattle_store_next_version(1,kind,len)||
       (len&&(!payload||!s20_printable(payload,len))))return S20_DENY;
    struct s20_pair before,after;
    int r=s20_load(slot,&before);
    if(r!=S20_OK)return r;
    uint32_t current=before.chosen-1,bank=1-current;
    uint32_t v=rattle_store_next_version(before.v[current],kind,len);
    uint32_t lba=rattle_store_slot_sector(slot,bank);
    if(!v||!lba||lba>64||lba==rattle_store_slot_sector(slot,current))return S20_DENY;
    uint8_t frame[S20_SECTOR];
    s20_encode(frame,slot,v,kind,payload,len);
    if(s20_decode(slot,frame)!=v)return S20_DENY;
    // After this point any I/O failure is uncertain, never reported as success.
    if(!s20_write_flush(lba,frame))return S20_UNCERTAIN;
    if(s20_load(slot,&after)!=S20_OK||after.chosen!=bank+1||
       after.v[bank]!=v||!s20_equal(after.data[bank],frame,S20_SECTOR)||
       !s20_equal(after.data[current],before.data[current],S20_SECTOR))return S20_UNCERTAIN;
    return S20_OK;
}
static int s20_mount(void) {
    uint8_t header[S20_SECTOR];
    if(!s20_read(0,header)||!s20_header_ok(header))return 0;
    struct s20_pair p;
    for(uint32_t slot=0;slot<S20_SLOTS;slot++)if(s20_load(slot,&p)!=S20_OK)return 0;
    return 1;
}
