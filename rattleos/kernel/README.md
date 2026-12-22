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
| `syscalls/` | Historical ring-3 trap/return dispatch; prior leaf profiles deny all system calls |
| `userspace/` | Ring-3 state and runtime composition |
| `admission/` | Package identity, admission proof, W^X loader, fixed RCS-1 reference and conformance |
| `loader/` | Milestone 15 phase proof, exact leaf, replacement loader adapter and conformance (separate development target) |
| `target/` | Milestone 16 RFX-2 ABI proof, two exact direct-object layouts, unified phase-gated execution and conformance |
| `memory17/` | Milestone 17 ownership and PTE flag proof, physical frame-pair check, supervisor alias protection and conformance |
| `sched18/` | Milestone 18 finite grants, exact tick debit, interrupt routing, frame validation and hardware timer test harness |
| `trust19/` | Milestone 19 kernel mappings, boot parser bounds, protection probes, exact proof leaves and link audit |
| `storage20/` | Milestone 20 record format, proof-checked recovery, IDE polling and fault-injection tests |
| `device21/` | Milestone 21 port capability and ATA protocol proof leaves, checked adapters, native and linked-image tests |
| `sys22/` | Milestone 22 syscall contract, exact shim and abstract machine path, trusted checked adapter and tests |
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

## Open Rattle candidate kernel (separate development profile)

After the restricted migration probe passed on the user's host, the next
step is re-proving the actual kernel and regenerating a reference package
with the independently bootstrapped candidate, without replacing the
historical trust pins. From the repository root:

```sh
make -C rattleos/kernel candidate-run
# Or build/replay without starting QEMU:
make -C rattleos/kernel candidate-build
```

Host proof replay (including migration, package, loader and AnTT checks)
uses all CPUs in the build process's affinity mask by default. Override with
`RATTLE_THREADS=12 make -C rattleos/kernel candidate-run` or use the same
setting with `loader15-run`, `target16-run`, `memory17-run` and `*-build`. More workers can require more RAM;
exact theorem, verdict, machine-leaf and negative checks remain mandatory.
The resolved worker count is logged and recorded in evidence.json.
The historical reproduction targets remain pinned to their original settings;
the guest stays single-vCPU.

The default candidate checkout is `$HOME/src/open-rattle-candidate`;
override with `CANDIDATE_REPO=/absolute/path`. The builder requires the
pinned candidate revision `4e520eef2f93859aea061e858b5d61e2b1b38e5c`,
a clean tracked checkout and the two exact tool identities reported in
the successful migration run. It refuses tool or source drift. It
reruns all four migration stages in a fresh workspace, checks that the
local candidate logic manifest agrees before and after the kernel build,
and records the manifest hashes. The generated call table is still a
candidate build input, not an independently qualified trust root.

A distinct **development-only** RPK profile is populated from the same
pinned RCS-1 schema and source. Its candidate logic manifest is local
policy input, not an identity supplied by the package. An independent
fresh replay must reproduce the candidate package's theorem and ELF
exactly, with compiler fallback disabled. All 26 historical negative
package cases must be rejected. The historical policy must reject the
candidate profile. The allocator, scheduler and admission theorems are
replayed with three deliberately false implementation rejection checks.

All five machine-code leaves (allocator, scheduler, gate, resource
status and resource transition) must be byte-identical to the historical
audited slices before running native tests or booting. No candidate
Linux-target verdict is executed. The candidate profile derives the two
package offsets from bounded ELF symbol and section checks and binds the
exact re-proved package hash to the kernel. The final ELF/Multiboot checks,
four historical native suites and 404,096 resource-transition native
cross-checks must pass. Strict mode still denies every current package.

Each run writes to its own ignored `build/candidate-kernel-*/out/`
directory. It never replaces historical compiler binaries or packages.
There is no automatic promotion to a production trust policy. The
`candidate-run` target uses the same offline one-vCPU QEMU launch;
type `poweroff` in the guest. Evidence is recorded after successful
build checks and updated on successful guest shutdown.

The candidate packaging, relocation/offset binding, negative package
suite and native/link checks were exercised during authoring with
historical proof-derived artifacts repackaged under the new development
profile, not with actual candidate output. The historical build also
remained byte-identical under matching inputs/tools. On 2026-12-20 the
user reported a successful fresh candidate build and QEMU boot using
RattleOS revision `4d0018b3a0db1a1c7106420014e5c8478d8d5768`. The
guest passed the admission conformance tests, returned status 0 and
updated value 50 for `run charge 100 20 30`, passed `gatetest`, and
shut down through the success port. See [assurance evidence](../docs/ASSURANCE.md#candidate-kernel-conformance).
This user-reported run is not independently attested; the generated
call table, toolchain/checker trust and wider machine correspondence
still require review. Any difference in exact audited leaves, package
replay, negative checks or link/boot requirements stops the build.

## Milestone 15 loader foundation

```sh
make -C rattleos/kernel loader15-run
# Or replay proofs/build without QEMU:
make -C rattleos/kernel loader15-build
```

This separate profile extends the pinned Open Rattle candidate with a total
Rattle transition contract, negative theorem test, exact 34-byte machine
leaf and new loader adapter. The six ordered phases cover admission,
staging, seal authorization, entry authorization, return and reclamation.
Boot-time fault injections exercise copy corruption, user aliases and a
failed seal while the page tables are inactive. The previous kernel and
candidate targets and strict deny-all policy remain unchanged.

The historical source proof and false-implementation rejection passed;
local kernel link and native suites passed with historical artifacts.
The user reported successful fresh candidate replay, QEMU boot, all loader
rollback tests, 30 ring-3 entries without unexpected faults/timeouts and
normal success-port shutdown on revision `e5ea619f834a9bfdae129ca576d039d7cd48b853`.
This is not independently attested. The new automatic host thread setting
is separate from this reported run and still needs full candidate replay.
See [loader contract, evidence and remaining trust boundaries](loader/README.md).

## Milestone 16 freestanding target integration

```sh
make -C rattleos/kernel target16-run
# Build and replay without starting QEMU:
make -C rattleos/kernel target16-build
```

This development profile shares the six-phase loader with the RPK reference
leaves and admits only two independently checked exact 83-byte RFX-2 layouts
of the same three-function program. A new total Rattle ABI grant contract
checks the 16-byte extra stack floor, sufficient modeled instruction/data
access budgets, and zero heap; the existing admission leaf checks mode,
identity and frames. Host tests exercised the alternate machine proof,
negative proof controls, 248,832 ABI vectors, 204,394 direct-object calls
and the final kernel link using historical artifacts. Fresh candidate replay
and QEMU conformance were subsequently reported successful by the user: 57 ring-3 entries, 36 denials, zero unexpected faults/timeouts and success-port shutdown. See the [RFX-2 target contract](target/README.md) and assurance registry.

## Milestone 17 memory and privilege foundation

```sh
make -C rattleos/kernel memory17-run
# Build only:
make -C rattleos/kernel memory17-build
```

This profiles the fixed 3,584-frame pool with 4 KiB supervisor NX aliases, a proved ownership state transition, exact PTE flags and distinct bounded frame IDs. Sealed executable frames are supervisor RO+NX while user RX; the inactive user hierarchy is destroyed before unseal, scrub and release. The boot checks include a real deliberate supervisor write-protection page fault. Host historical proof/negative cases, native tests and kernel link passed; fresh candidate replay and QEMU conformance were subsequently reported successful by the user, including two actual WP probes and no outstanding loader roles. No general page-table or hardware theorem is claimed. See the [memory profile and test instructions](memory17/README.md).

## Milestone 18 interrupt and scheduling foundation

```sh
make -C rattleos/kernel irq18-run
# Build only:
make -C rattleos/kernel irq18-build
```

The previous profiles are preserved. Worker starts now have finite proved grants, charged by the actual PIT IRQ through the same total debit rule used for the fixed userspace budget. A full-width proved classifier governs the kernel/user interrupt paths under trusted observation of frame and context. Historical replay, three negative implementations, native vectors and composed schedules, and final image tests passed locally. Fresh candidate replay and QEMU conformance were subsequently reported successful by the user, including the repeated actual PIT budget/timeout test and normal shutdown. See [IRQ18 design, commands and remaining limitations](sched18/README.md). A deliberate ring-3 timeout is expected in the guest test; `irqstats` separates intentional timeouts from the general counter.


## Milestone 19 kernel trust foundation

```sh
make -C rattleos/kernel trust19-run
# Build only:
make -C rattleos/kernel trust19-build
```

The kernel image itself is split into RX text, RO+NX constants and RW+NX data before allocator/scheduler testing; unused bootstrap aliases are removed. Three total Rattle policy decisions govern the permission flags, boot pointer bounds and variable record traversal. The build replays earlier proofs, pins the three exact new leaves, tests the parser and 15,416,497 native inputs, audits final ELF regions and emits a partial trust ledger. In the guest, `truststats` checks mappings and counters, and `trusttest` repeats two deliberate supervisor write-protection faults and one data-execution NX fault. Historical proof/native and link evidence passed locally; the pinned candidate's fresh replay and actual guest tests were subsequently reported successful by the user. See [Trust19 design](trust19/README.md). Neither the privileged adapter nor the entire boot chain is verified; strict mode still denies all packages.


## Milestone 20 persistent record store

```sh
make -C rattleos/kernel storage20-run
# Build only:
make -C rattleos/kernel storage20-build
```

This profile preserves Trust19 and adds a 1 MiB persistent lab file under `build/storage20.img`. QEMU uses its `pc` machine and a dedicated primary-master IDE disk (older profiles retain q35 with no disk). Three total Rattle functions govern two-copy recovery, bounded sector addresses and version advancement. A privileged poll-only adapter performs a single-sector copy-on-write, flush and exact readback; a fixed test slot is separate from the 31 user slots. Use `fsput 1 hello`, `fsget 1`, `fsstat`, `fsdel 1` and `fstest`. The historical proof/native/link validation passed; fresh candidate replay, actual IDE operations, repeat scratch test and shutdown were reported successful by the user. Cross-boot persistence was subsequently confirmed in the milestone 21 guest. See [RFS-20 design and acceptance criteria](storage20/README.md). Storage data is not mapped for execution and strict admission remains unchanged.


## Milestone 21 checked device capabilities

```sh
make -C rattleos/kernel device21-run
# Build only:
make -C rattleos/kernel device21-build
```

The same RFS-20 lab disk is reused. The new profile places all C kernel port accesses behind explicit capability, width and direction checks, enforces exact ATA command/data/flush phases, uses bounded poll counts and poisons failed device transactions. Historical proofs, three negative variants, 12 native suites (including actual ATA adapter mock), and final link/I/O audit passed locally. The user subsequently reported successful live guest device tests and persistent records across boot; no shutdown log was included. Guest commands `devstats` and `devtest` provide accounting and repeat tests; `fsget 1` and `fsget 2` can verify records after the earlier shutdown. See [device21](device21/README.md). The two pre-C emergency exit instructions and privileged implementation/hardware remain trusted; no general device proof or new user admission is claimed.


## Milestone 22 contract syscall ABI

```sh
make -C rattleos/kernel sys22-run
# Build only:
make -C rattleos/kernel sys22-build
```

The SYS22 profile keeps every earlier loader, device and storage restriction. Only an exact 20-byte shim can make the native scalar syscalls: version, capability-gated printable ASCII, and remaining credits. Every positive-credit attempt is charged. Four Rattle total policies, an exact abstract path model and negative controls passed with historical proof-derived inputs; linked-image audits and 14 native suites passed. Fresh candidate replay and QEMU remain pending. Use `sysstats`, `systest`, and `syscall 2 65 2 1` to test resource accounting and the bounded console effect. See [SYS22 design and acceptance criteria](sys22/README.md). No general userspace, raw ELF path, or strict authorization is added.
