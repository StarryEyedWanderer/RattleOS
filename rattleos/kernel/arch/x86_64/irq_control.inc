static inline void irq_off(void) { __asm__ volatile("cli":::"memory"); }
static inline void irq_on(void) { __asm__ volatile("sti":::"memory"); }
