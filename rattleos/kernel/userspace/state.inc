#define USER_BASE 0x40000000ull
#define USER_TOP 0x40200000ull
#define USER_STACK_LO (USER_TOP-4096ull)
#define USER_PAGES 512u
#define RETURN_SENTINEL (USER_BASE+4096ull)
#define EXITED 1u
#define FAULTED 2u
#define TIMEOUT 3u
#define LOAD_FAILED 4u
#define USER_BUDGET 100u
#define PTE_P 1ull
#define PTE_W 2ull
#define PTE_U 4ull
#define PTE_NX (1ull<<63)
extern uint64_t gdt[],pd[];
extern uint8_t user_kernel_stack[],user_kernel_stack_top[];
extern void enter_user(uint64_t entry,uint64_t sp,uint64_t cr3,uint64_t a,uint64_t b,uint64_t c);
extern void syscall_entry(void);
extern const uint8_t rpk_start[],rpk_end[],raw_elf_start[],raw_elf_end[];
static uint8_t forged_package[RPK_SIZE];
struct __attribute__((packed)) tss64 {
    uint32_t reserved0;
    uint64_t rsp[3],reserved1,ist[7],reserved2;
    uint16_t reserved3,iomap;
};
_Static_assert(sizeof(struct tss64)==104,"TSS layout");
_Static_assert(offsetof(struct tss64,rsp)==4,"RSP0 offset");
static struct tss64 tss;
static uint64_t user_pml4[512] __attribute__((aligned(4096)));
static uint64_t user_pdpt[512] __attribute__((aligned(4096)));
static uint64_t user_pd[512] __attribute__((aligned(4096)));
static uint64_t user_pt[512] __attribute__((aligned(4096)));
static uint32_t user_phys[USER_PAGES]; // verified allocator page IDs, 0 = unmapped
static uint64_t kernel_cr3,user_started;
static volatile uint32_t user_active;
static uint32_t user_kind;
static uint64_t user_result,user_runs,user_faults,user_timeouts,user_denied,exec_maps;
static uint32_t active_mode=1; // development-only; strict is a one-way lock

/* Assembly records the selector seen on the user-exit path. */
volatile uint16_t user_exit_ss;
