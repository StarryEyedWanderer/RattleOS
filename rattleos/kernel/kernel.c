#include <stdint.h>
#include <stddef.h>
#include "memory/allocator.h"
#include "sched/scheduler.h"
#include "drivers/serial_ring.h"
#include "arch/x86_64/port_io.inc"
#include "drivers/serial_output.inc"
#include "arch/x86_64/irq_control.inc"
#include "drivers/serial_input.inc"
#include "core/console.inc"
#include "arch/x86_64/idt_state.inc"
#include "sched/task_state.inc"
#include "drivers/pic_eoi.inc"
#include "userspace/runtime.inc"
#include "arch/x86_64/interrupts.inc"
#include "drivers/legacy_irq.inc"
#include "sched/scheduler.inc"
#include "arch/x86_64/trap_test.inc"
#include "memory/boot_map.inc"
#include "shell/parse.inc"
#include "memory/diagnostics.inc"
#include "shell/commands.inc"
void kernel_main(uint32_t boot_info) {
    uart_init();
    print("\n====================================\n"
          " RattleOS 0.0.8 - Verified admission lab\n"
          " x86-64 | no Linux | offline | development\n"
          "====================================\n");
    uint32_t lo,hi;
    __asm__ volatile("rdmsr":"=a"(lo),"=d"(hi):"c"(0xc0000080u));
    (void)hi;
    if (!(lo&0x400)) fail("CPU not in long mode");
    print("[PASS] CPU in 64-bit long mode\n");
    idt_init();
    if (!trap_test()) fail("IDT breakpoint");
    print("[PASS] IDT installed; INT3 exception returned safely\n");
    print("Multiboot info: "); hex(boot_info); put('\n');
    if (!map_from_boot(boot_info)) fail("Invalid or missing Multiboot memory map");
    print("[PASS] Validated boot memory map; kernel and low RAM excluded\n");
    if (!allocator_test()) fail("Physical frame allocator");
    print("[PASS] Rattle-controlled physical allocator: exhaustion, bounds, reuse, double-free denial and zeroing\n");
    mem();
    scheduler_init();
    print("[BOOT] Enabling PIC, PIT 100 Hz and COM1 receive IRQs...\n");
    drivers_init();
    irq_on();
    if(!scheduler_test()) fail("Preemption and pause test");
    print("[PASS] Hardware timer interrupts and preemptive context switching\n");
    print("[PASS] Independent worker stacks, register guards, pause and resume\n");
    jobs();
    irq_off();
    if(!user_arch_init()) fail("CPU lacks SYSCALL or NX support");
    irq_on();
    print("[PASS] Ring-3 GDT, TSS, SYSCALL MSRs and NX configured\n");
    print("[BOOT] Verifying admission decisions before enabling executable mappings...\n");
    prepare_forgery();
    if(!exact_package(rpk_start,package_size()))fail("Bundled package identity");
    print("[PASS] Exact proof-replayed RPK identity checked in kernel\n");
    if(!gate_test())fail("Proof-based admission gate");
    print("[PASS] Mandatory gate for all ring-3 execution; legacy ELF loader removed\n");
    user_stats();
    print("Type help. Development reference only; strict mode denies all current packages.\n");
    shell();
    fail("Shell returned");
}
