#ifndef SCHEDULER_H
#define SCHEDULER_H
#include <stdint.h>
#include <stddef.h>
#define TASKS 3u
#define STACK_BYTES 16384u
#define GUARD 0x631a9dbe52415454ull
// Layout of stack immediately after interrupt stubs save 15 general registers.
// Long mode interrupt frames include the saved SS:RSP even at the same CPL.
struct irq_frame {
    uint64_t r15,r14,r13,r12,r11,r10,r9,r8,rbp,rdi,rsi,rdx,rcx,rbx,rax;
    uint64_t vector,error,rip,cs,rflags,rsp,ss;
};
_Static_assert(sizeof(struct irq_frame)==176,"interrupt frame size");
_Static_assert(offsetof(struct irq_frame,vector)==120,"interrupt vector offset");
_Static_assert(offsetof(struct irq_frame,rip)==136,"interrupt RIP offset");
_Static_assert(offsetof(struct irq_frame,rsp)==160,"interrupt RSP offset");
extern uint32_t rattle_pick(uint32_t current,uint32_t ready1,uint32_t ready2);
// Initialize a fresh kernel-only context. RSP is SysV-aligned at function entry.
// It has a reserved word at the top for the worker's stack sentinel.
static inline struct irq_frame *make_frame(uint8_t *stack,uint32_t id,uintptr_t entry) {
    uintptr_t top=((uintptr_t)stack+STACK_BYTES)&~(uintptr_t)15;
    uintptr_t initial_rsp=top-8;
    struct irq_frame *f=(struct irq_frame *)(initial_rsp-sizeof *f);
    for(size_t i=0;i<sizeof *f;i++) ((uint8_t *)f)[i]=0;
    *(uint64_t *)stack=GUARD;
    *(uint64_t *)initial_rsp=0;
    f->rdi=id; f->rip=entry; f->cs=8; f->rflags=0x202; f->rsp=initial_rsp; f->ss=0x10;
    return f;
}
// Bounds-check before using a frame selected by Rattle. Slot 0 is always ready.
static inline uint32_t checked_pick(uint32_t current,uint32_t ready1,uint32_t ready2) {
    if(current>=TASKS || ready1>1 || ready2>1) return UINT32_MAX;
    uint32_t next=rattle_pick(current,ready1,ready2);
    if(next>=TASKS || (next==1 && !ready1) || (next==2 && !ready2)) return UINT32_MAX;
    return next;
}
#endif
