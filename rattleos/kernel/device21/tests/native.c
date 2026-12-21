#include <stdint.h>
#include <stddef.h>
#include "device21/gate.inc"
#include "device21/phase.inc"
#include "device21/controls.inc"
// Mock hardware functions: the gate must cause zero effects on denial.
static uint64_t effects;
uint8_t d21_raw_in8(uint16_t p){effects++;return (uint8_t)p;}
uint16_t d21_raw_in16(uint16_t p){effects++;return p;}
void d21_raw_out8(uint16_t p,uint8_t v){(void)p;(void)v;effects++;}
void d21_raw_out16(uint16_t p,uint16_t v){(void)p;(void)v;effects++;}
void d21_raw_out32(uint16_t p,uint32_t v){(void)p;(void)v;effects++;}
static uint32_t expect_port(uint32_t d,uint32_t p,uint32_t op) {
    switch(d) {
    case 1:return (op==1&&(p==0x3f8||p==0x3fd))||(op==2&&p>=0x3f8&&p<=0x3fc);
    case 2:return (op==1&&(p==0x20||p==0xa0))||(op==2&&(p==0x20||p==0x21||p==0xa0||p==0xa1));
    case 3:return op==2&&(p==0x40||p==0x43);
    case 4:return (op==1&&(p==0x1f4||p==0x1f5||p==0x1f7||p==0x3f6))||
        (op==2&&((p>=0x1f2&&p<=0x1f7)||p==0x3f6))||((op==3||op==4)&&p==0x1f0);
    case 5:return op==2&&p==0x80;
    case 6:return op==5&&p==0xf4;
    default:return 0;
    }
}
static uint32_t expect_begin(uint32_t i,uint32_t a,uint32_t c,uint32_t l) {
    if(i==0&&a==0&&c==236&&l==0)return 1;
    if(i==1&&a<=1&&c==32&&l<=64)return 2;
    if(i==1&&a==1&&c==48&&l>=1&&l<=64)return 3;
    return 0;
}
static uint32_t expect_event(uint32_t p,uint32_t w,uint32_t e) {
    if(w&&w<=256&&((e==1&&(p==1||p==2))||(e==2&&p==3)))return 1;
    if(w)return 0;
    if((e==3&&(p==1||p==2))||(e==4&&p==5))return 2;
    if(e==3&&p==3)return 3;
    if(e==5&&p==4)return 4;
    return 0;
}
static int test_ports(void) {
    const uint32_t edges[]={0,1,32,244,496,503,1016,1021,65535,65536,UINT32_MAX};
    // Every 16-bit port, widths/ops, and capability IDs plus wider values.
    for(uint32_t d=0;d<=7;d++)for(uint32_t p=0;p<=65535;p++)for(uint32_t o=0;o<=6;o++)
        if(rattle_device_port_allowed(d,p,o)!=expect_port(d,p,o))return 0;
    for(unsigned d=0;d<11;d++)for(unsigned p=0;p<11;p++)for(unsigned o=0;o<11;o++)
        if(rattle_device_port_allowed(edges[d],edges[p],edges[o])!=expect_port(edges[d],edges[p],edges[o]))return 0;
    // All five wrapper kinds; permitted effects happen once, denied none.
    for(uint32_t d=0;d<=7;d++)for(uint32_t p=0;p<=1024;p++)for(uint32_t o=1;o<=5;o++){
        uint64_t before=effects;uint8_t v8=0;uint16_t v16=0;int r;
        switch(o){
        case 1:r=d21_try_r8(d,p,&v8);break;
        case 2:r=d21_try_w8(d,p,0);break;
        case 3:r=d21_try_r16(d,p,&v16);break;
        case 4:r=d21_try_w16(d,p,0);break;
        default:r=d21_try_w32(d,p,0);break;
        }
        if(r!=(int)expect_port(d,p,o)||effects!=before+(uint64_t)r)return 0;
    }
    uint64_t before=effects;
    if(!d21_controls()||effects!=before)return 0;
    return 1;
}
static int test_ata(void) {
    for(uint32_t i=0;i<=3;i++)for(uint32_t a=0;a<=3;a++)for(uint32_t c=0;c<=255;c++)for(uint32_t l=0;l<=65;l++)
        if(rattle_device_ata_begin(i,a,c,l)!=expect_begin(i,a,c,l))return 0;
    for(uint32_t p=0;p<=6;p++)for(uint32_t w=0;w<=257;w++)for(uint32_t e=0;e<=6;e++)
        if(rattle_device_ata_event(p,w,e)!=expect_event(p,w,e))return 0;
    const uint32_t v[]={0,1,2,3,4,5,6,32,48,64,65,231,236,255,256,257,UINT32_MAX};
    for(unsigned a=0;a<17;a++)for(unsigned b=0;b<17;b++)for(unsigned c=0;c<17;c++){
        if(rattle_device_ata_event(v[a],v[b],v[c])!=expect_event(v[a],v[b],v[c]))return 0;
        for(unsigned d=0;d<17;d++)
            if(rattle_device_ata_begin(v[a],v[b],v[c],v[d])!=expect_begin(v[a],v[b],v[c],v[d]))return 0;
    }
    for(unsigned kind=1;kind<=3;kind++) {
        struct d21_ata_state s={0,0};
        if(!d21_begin(&s,kind!=1,kind==3,kind==1?236:kind==2?32:48,kind==3?64:0))return 0;
        for(unsigned n=0;n<256;n++) {
            if(d21_event(&s,D21_DATA_DONE)||d21_event(&s,D21_FLUSH_BEGIN)||
               d21_event(&s,kind==3?D21_READ_WORD:D21_WRITE_WORD)||
               !d21_event(&s,kind==3?D21_WRITE_WORD:D21_READ_WORD)||s.words!=255-n)return 0;
        }
        if(d21_event(&s,kind==3?D21_WRITE_WORD:D21_READ_WORD)||!d21_event(&s,D21_DATA_DONE))return 0;
        if(kind==3&&(!d21_event(&s,D21_FLUSH_BEGIN)||!d21_event(&s,D21_FLUSH_DONE)))return 0;
        if(s.phase||s.words)return 0;
    }
    return 1;
}
int main(void){if(!test_ports())return 1;if(!test_ata())return 2;return 0;}
