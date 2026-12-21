// The exact same parser is exercised natively and before reading the VM map.
// This only changes the metadata; it never dereferences synthetic RAM.
static int trust19_map_test(void) {
    uint8_t m[48]={0};
    m[0]=20;m[6]=0x20;m[13]=0x30;m[20]=1; // 2 MiB, three 4KiB pages
    m[24]=20;m[29]=0x20;m[30]=0x20;m[37]=0x10;m[44]=2; // reserve third
    if(!init_map(m,sizeof m)||count_state(FREE)!=2||states[FIRST]!=FREE||
       states[FIRST+1]!=FREE||states[FIRST+2]!=UNAVAILABLE)return 0;
    if(init_map(m,47)||count_state(FREE))return 0;
    m[24]=255;
    if(init_map(m,sizeof m)||count_state(FREE))return 0;
    m[24]=20;
    return init_map(m,sizeof m)&&count_state(FREE)==2;
}
