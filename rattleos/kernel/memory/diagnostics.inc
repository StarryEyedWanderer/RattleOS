static void mem(void) {
    uint32_t free=count_state(FREE),used=count_state(USED);
    print("Usable pool: "); dec(free+used); print(" pages / "); dec((free+used)*4); print(" KiB\n");
    print("Free: "); dec(free); print(" | Allocated: "); dec(used);
    print(" | Unavailable in pool: "); dec(count_state(UNAVAILABLE)); put('\n');
}
static void describe(uint32_t p) {
    print("page "); dec(p); print(" physical="); hex((uint64_t)p*PAGE_SIZE);
}
