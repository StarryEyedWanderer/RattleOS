# RattleOS roadmap: mandatory verification

The objective is an OS where admitted code is tied to precise, machine-checked specifications of success, failures, resources and effects. An executable is not authorized by its own metadata, a successful test, a hash alone, or an unsupported assumption.

## Development milestones

| Step | Status | Achievement |
|---|---|---|
| 1–3 | Demonstrated | Rattle/AnTT, verified executable, Linux-backed BusyBox lab and bounded allocator comparison |
| 4–5 | Demonstrated | Admission and Linux enforcement; live process reservations and reclamation |
| 6 | Demonstrated | Dedicated virtual storage and layout checks |
| 7 | Demonstrated | Freestanding scalar leaf, no Linux guest |
| 8 | Demonstrated | Independent x86-64 kernel, physical allocator, exception handling |
| 9 | Demonstrated | Preemptive scheduler and independent worker stacks |
| 10A | Demonstrated (0.0.7a) | Ring-3 ELF, subset of Linux syscalls, fault and timer containment; subsequently restricted by admission |
| 10B | Demonstrated | RCS-1 schema and resource-accounting reference theorem |
| 11 | Demonstrated | RPK-1 reference replay and 26 negative package tests |
| 12 | Demonstrated | Mandatory ring-3 gate; only a reference development profile, strict mode denies all current packages |
| 13 | Demonstrated | RFX-1 restricted direct-object linking and freestanding conformance |
| 14 | Demonstrated in QEMU | RFX-P1 finite machine semantics for exact image; 3,197 test vectors at each of two placements, ten denied requests; wrapper and full hardware correspondence not proved |
| 14.5 | Development conformance demonstrated; trust review pending | Independent community compiler bootstrap, exact RFX image and machine-proof replay, separate candidate kernel/package proof replay, negative/native suites and offline QEMU boot/shutdown reported successful; historical pins unchanged |
| 15 | Development conformance demonstrated in QEMU (user-reported) | Total Rattle phase-transition theorem, negative proof, exact 34-byte leaf, native transition checks, fail-closed ring-3 loader adapter and inactive-table fault tests; complete boot and privileged hardware refinement remain open |
| 16 | Development conformance demonstrated in QEMU (user-reported) | Two distinct direct-object layouts of the same three-function program, exact machine proofs, Rattle ABI-grant theorem, actual shared loader path and native/link checks; general object/relocation refinement remains open |
| 17 | Development conformance demonstrated in QEMU (user-reported) | Three total policy functions; exact machine leaves; 3,584 split pool mappings, code/stack ownership, supervisor RO+NX seal, destruction-before-release and deliberately induced WP fault test; full privileged/hardware proof remains open |
| 18 | Development conformance demonstrated in QEMU (user-reported) | Three total Rattle policies, finite worker grants, saturating shared timer debit, classified kernel/user interrupt paths, actual PIT-test harness and native composed schedules; full concurrency and hardware proof remains open |
| 19 | Development conformance demonstrated in QEMU (user-reported) | Three total boot/mapping policy leaves, kernel permission split, bounds-checked map records, exact ELF audit and deliberate WP/NX fault tests; remaining trust inventoried, full kernel proof open |
| 20 | Development conformance demonstrated in QEMU (user-reported); separate reboot read confirmed in milestone 21 | Three total Rattle recovery/sector/version decisions, two-sector copy-on-write, per-record tombstones and exact flush/readback, 2,052 modeled interrupted writes; device and full transaction refinement remain open |
| 21 | Development live conformance demonstrated in QEMU (user-reported); shutdown not shown | Three total Rattle port/ATA decisions, explicit capabilities for COM1/PIC/PIT/IDE/delay/exit, 256-word transfers, flush sequencing, bounded polling and exact linked I/O audit; hardware, MMIO/DMA and full driver refinement open |
| 22 | Restricted syscall ABI implemented; fresh candidate/QEMU pending | Four total Rattle policies, exact 20-byte abstract machine path, finite credits and scalar capability/response contracts, live-path adapter native tests; general runtime and privileged refinement open |

Demonstrated means the user reported the corresponding conformance runs; it does **not** mean that all code in a milestone has a theorem.

## Active tracking

- [#1 — Qualify the pinned Open Rattle toolchain](https://github.com/StarryEyedWanderer/RattleOS/issues/1) (14.5)
- [#2 — Verify the boot/loader trust boundary](https://github.com/StarryEyedWanderer/RattleOS/issues/2) (15)
- [#3 — Generalize the freestanding target and ABI](https://github.com/StarryEyedWanderer/RattleOS/issues/3) (16)
- [#4 — Reproducible proof replay and QEMU conformance](https://github.com/StarryEyedWanderer/RattleOS/issues/4) (infrastructure)

## Next milestones (proposed; refine acceptance criteria before implementation)

15. **Verified boot and loader foundation:** [loader foundation](kernel/loader/README.md) implemented with a proved phase-transition rule and explicit trusted observations; fresh candidate replay and guest denial/rollback tests reported successful. Still open: qualified boot root, full privileged adapter/control-flow refinement, machine-level hardware correspondence and global executable immutability.
16. **Freestanding target integration:** [RFX-2 foundation](kernel/target/README.md) implements two exact linked layouts of the same source call graph, independent checked machine paths, bounded ABI grants and six-phase kernel admission. Fresh candidate replay/guest conformance reported successful; still open: general object-to-machine correspondence and supported additional source programs, instructions and relocation classes.
17. **Memory and privilege:** [restricted foundation](kernel/memory17/README.md) implements proved ownership/permission/frame-pair decisions, checked mappings, sealing and reclamation. Fresh candidate replay and guest tests reported successful; still open: complete formal page-table/ledger refinement, kernel/user privilege-transition proof, arbitrary address spaces and SMP.
18. **Interrupts and scheduling:** [restricted foundation](kernel/sched18/README.md) implements finite worker grants, proved tick debit and interrupt action classification, and actual PIT test harness. Fresh candidate replay and QEMU tests reported successful; still open: full formal frame/privilege bridge, asynchronous concurrency, fairness and hardware correspondence.
19. **Boot and runtime trust reduction:** [restricted foundation](kernel/trust19/README.md) implements three total policy decisions, kernel image W^X after sealing, boot bounds and record traversal, and a partial trust ledger. Fresh candidate replay and QEMU conformance reported successful. Still open: pre-seal chain, full C/assembly refinement, machine semantics, toolchain and hardware qualification.
20. **Verified storage:** [restricted foundation](kernel/storage20/README.md) implements proved scalar version, address and recovery contracts, bounded records, tombstones, flush/readback, and native crash-model tests. Fresh candidate replay and actual IDE conformance reported successful; reboot persistence subsequently confirmed by user in milestone 21. Still open: complete formal transaction refinement, device/durability model, multi-record transactions, general filesystem and machine-level correspondence.
21. **Drivers and device boundaries:** [restricted foundation](kernel/device21/README.md) adds proved port direction/width/capability and ATA command/transfer/flush decisions on the existing QEMU PIO devices, bounded polling and native/linked checks. The user reported successful live conformance, repeated device tests and reboot persistence. Still open: full register-value, interrupt/device and privileged control-flow refinement, MMIO/DMA, virtio and hardware correspondence.
22. **Verified syscall ABI and userspace runtime:** [restricted foundation](kernel/sys22/README.md) implements four total grant/routing/response/trace policies and an exact 20-byte two-call abstract machine path, scalar requests, explicit errors and finite credits. Historical checks passed; fresh candidate and live QEMU conformance pending. Still open: general verified programs, composed dependency/resource contracts and full CPU/privileged runtime refinement.
23. **General proof-carrying packages:** package registry/source distribution integration where useful, independent proof replay, immutable authorized mappings, dependency and model identity checks; no unchecked compatibility path.
24. **Whole-system strict mode:** enumerate every reachable executable path and remaining root of trust; demonstrate proofs compose and unproved/incomplete/mismatched packages cannot execute. Stay in development mode until this review succeeds.

The future sequence is a proposed research plan, not a promise that these proofs or interfaces already exist. QEMU first, no physical installation or internet-facing untrusted code until the trust boundaries are established.
