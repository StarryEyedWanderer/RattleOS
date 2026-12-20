# RattleOS kernel

**Development-only x86-64 kernel, extracted from the demonstrated milestone 12
(0.0.8) admission lab.** This is the live source tree for future OS work,
not a fully verified kernel or an alternative unproved boot path.

## Source layout

| Directory | Responsibility |
|---|---|
| `arch/x86_64/` | Multiboot entry, descriptor tables, interrupt/return assembly, privileged instructions, linker |
| `core/` | Console formatting and fatal shutdown |
| `memory/` | Physical allocator, boot memory map, user page mappings, Rattle/AnTT allocation proof |
| `sched/` | Task state, scheduling and preemption, Rattle/AnTT scheduling proof |
| `drivers/` | 16550 UART, serial ring, 8259 PIC and 8254 PIT |
| `syscalls/` | Ring-3 trap/return dispatch; all system calls denied by the current leaf profile |
| `userspace/` | Ring-3 state and runtime composition |
| `admission/` | Package identity, admission proof, W^X loader, fixed RCS-1 reference and conformance |
| `shell/` | Console command parsing and dispatch |
| `tests/` | Native allocator/scheduler/gate/IRET checks and unadmitted ELF fixture |
| `tools/` | Proof replay, pinned-leaf export, final-image checks and build driver |

`kernel.c` and `arch/x86_64/boot.S` are the composition roots. The small
`.inc` modules intentionally compile as a single C translation unit and a
single assembly unit, matching the historic declaration order and linkage.
This makes the first split mechanically comparable to the known kernel;
it is not yet an independently linked per-module ABI. Future independently
compiled modules must declare and check their interface contracts.

The existing `../milestones/` scripts are immutable historical artifacts.
No earlier Linux-backed environment, previous kernel build, or native ELF
loader is required for the new kernel build.

Milestones 13 and 14 are **separate** freestanding backend/model experiments
(not yet integrated into this kernel). Their source and exact-image proof
remain in `../milestones/` and `../proofs/`. See
[assurance](../docs/ASSURANCE.md) for the scope of every claim.

## Build and run

Linux x86-64 host; Python 3, GNU make, GCC, GNU binutils, Bubblewrap with working
unprivileged namespaces and the historical pinned Rattle/AnTT binaries and
logic source. QEMU is needed only for `make run`. From the repository root:

```sh
make -C rattleos/kernel check
make -C rattleos/kernel build
# Or build fresh and start the offline virtual machine:
make -C rattleos/kernel run
```

Defaults:

| Setting | Default |
|---|---|
| `RATTLE_SANDBOX` | `$HOME/src/rattle-sandbox` (historical tools under `rattle-x86_64-unknown-linux-musl/`) |
| `RATTLE_REPO` | `$HOME/src/rattle` (historical source with generated call table) |
| `RATTLEOS_REFERENCE_PACKAGE` | `$RATTLEOS_DIR/packages/resource-reference.rpk`, or `$HOME/src/rattleos-lab/packages/resource-reference.rpk` |
| `RATTLEOS_ACCEL` | `auto` (KVM if accessible, otherwise TCG) |

The builder generates and checks the exact historical logic manifest,
independently replays the pinned reference package's theorem and executable,
and generates fresh allocator, scheduler, and admission theorems and verified
verdicts. If the reference package does not exist, its source and proof in
`admission/reference/` allow reconstruction without an earlier milestone
build. Both paths require the same historical package digest and independent
replay. No checked or unproved binary is fetched automatically.

After reproducing the three audited leaves, the builder links the kernel,
checks the final ELF, and runs the four native tests in the sandbox. It
stores results in a unique ignored `build/kernel-*/out/` directory.
Only after all build checks pass does it write `evidence.json` and
`kernel.sha256`. The Rattle and AnTT tools are pinned but GNU tools may produce
different overall image bytes across host versions; the exact audited
leaf and RPK identities are mandatory. Failure to replay means failure
to produce completion evidence or launch QEMU.

The runtime is the historical development gate, not trusted mode. Only its
two pinned leaf slices can enter ring 3. `strict` locks the boot into deny-all
userspace. Do not supply real disks or network access; the run target uses
one vCPU, 64 MiB RAM and an offline virtual machine. `poweroff` exits normally.

## Refactor evidence and remaining limitations

The modular sources reconstruct the original C source and assembly exactly;
`make check` checks historical script and fixture identity plus this source
reconstruction. These regression checks are specific to the initial
refactor. Later substantive kernel changes require an explicit new
baseline/evidence update, not silent relaxation.

In the refactoring environment, the old monolithic and new modular source
built using the same GNU tools and the same existing proof-derived payloads
produced identical boot objects, kernel objects, ELF64 images and Multiboot
ELF32 images. The newly built native allocator, scheduler, gate and IRET
tests passed. Final embedded-leaf, package and load-segment checks passed.
An older saved image had a different generated raw ELF deny fixture;
the byte-for-byte comparison above controls for host tools and inputs.

Fresh theorem replay could not run there (Bubblewrap network namespace
creation was denied), and QEMU was unavailable. The complete build and
interactive boot must be run on a host that supports them. No proof or
VM result is claimed for an unexecuted step. No kernel image or generated
theorem is committed to Git.
