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
| 14.5 | Restricted probes passed; full qualification pending | Independent community compiler bootstrap, schema and negative controls, exact RFX image and machine-proof replay demonstrated; separate candidate-kernel build prepared for full kernel/package replay and trust review before changing trust pins |

Demonstrated means the user reported the corresponding conformance runs; it does **not** mean that all code in a milestone has a theorem.

## Active tracking

- [#1 — Qualify the pinned Open Rattle toolchain](https://github.com/StarryEyedWanderer/RattleOS/issues/1) (14.5)
- [#2 — Verify the boot/loader trust boundary](https://github.com/StarryEyedWanderer/RattleOS/issues/2) (15)
- [#3 — Generalize the freestanding target and ABI](https://github.com/StarryEyedWanderer/RattleOS/issues/3) (16)
- [#4 — Reproducible proof replay and QEMU conformance](https://github.com/StarryEyedWanderer/RattleOS/issues/4) (infrastructure)

## Next milestones (proposed; refine acceptance criteria before implementation)

15. **Verified boot and loader foundation:** define trusted root and explicit hardware/firmware assumptions, verify identity and immutable executable mappings, prove fail-closed control flow of a minimal loader; test tampered and unauthorized input without execution.
16. **Freestanding target integration:** establish a target/ABI contract, model relocations and stack/heap grants, prove object-to-loaded-byte semantics beyond one fixture; turn unsupported features into explicit rejection.
17. **Memory and privilege:** prove page ownership, mappings, permissions, non-aliasing, reclamation and transitions between kernel/user privilege.
18. **Interrupts and scheduling:** model exception and timer entry/exit, concurrency, task-state transitions, budget enforcement and recovery; prove invariants.
19. **Boot and runtime trust reduction:** replace or formally refine trusted C/assembly glue, verify machine-level runtime primitives, audit compiler/checker/native extensions and specify hardware assumptions.
20. **Verified storage:** specify crash behavior, permitted on-disk states, consistency, resource accounting and recovery; derive machine-level contracts.
21. **Drivers and device boundaries:** begin with QEMU serial/virtio, model device registers, MMIO/DMA and interrupt behavior; prove safe access and bounded effects.
22. **Verified syscall ABI and userspace runtime:** only supported verified operations, tested denial of undeclared access, proved error/resource contracts and dependency composition.
23. **General proof-carrying packages:** package registry/source distribution integration where useful, independent proof replay, immutable authorized mappings, dependency and model identity checks; no unchecked compatibility path.
24. **Whole-system strict mode:** enumerate every reachable executable path and remaining root of trust; demonstrate proofs compose and unproved/incomplete/mismatched packages cannot execute. Stay in development mode until this review succeeds.

The future sequence is a proposed research plan, not a promise that these proofs or interfaces already exist. QEMU first, no physical installation or internet-facing untrusted code until the trust boundaries are established.
