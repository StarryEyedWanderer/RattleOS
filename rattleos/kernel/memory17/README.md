# Milestone 17 — memory and privilege foundation

**Development-only, x86-64, one vCPU, fixed two-frame userspace.** Extends
RFX-2 and the six-phase loader without changing historical profiles or
strict deny-all policy. The user-reported milestone 16 QEMU run completed
57 ring-3 entries, 36 denials, zero unexpected user faults/timeouts and
success-port shutdown.

## What changes

The seven 2 MiB supervisor identity-map entries covering the allocator's
2–16 MiB region are split into 3,584 independent 4 KiB PTEs (28 KiB of
page tables). Every pool alias is supervisor-only and NX. A sealed code
frame also becomes read-only in the supervisor identity map before it
gets an executable user mapping. Stack and other pool frames stay NX.
CR0.WP is required, and the adapter invalidates the supervisor TLB entry
on permission changes. The old 64 MiB bootstrap mapping remains in use
outside the pool.

The three total Rattle functions in [proof/main.rt](proof/main.rt), with
AnTT obligations discharged in [proof/Lib.antt](proof/Lib.antt), define:

| Function | Contract |
|---|---|
| owner_step | Accept exactly six legal transitions, only with inactive user context and no present user mapping of the frame; zero denies |
| flags | Exact PTE flags for each role/view encoding, zero for unsupported combinations |
| pair_ok | Distinct physical page IDs, each within 512–4,095 |

The physical allocator state remains independent of loader ownership.
A role of 0 means no loader owner, not necessarily a free frame. Generic
allocation/free cannot change a frame while it is loader-owned.

| Role | Supervisor alias | User view |
|---|---|---|
| No loader owner | RW+NX | None |
| Staging code | RW+NX | RW+NX while hierarchy inactive |
| Sealed code | RO+NX | RX |
| Stack | RW+NX | RW+NX |

The six transitions are acquire staging, acquire stack, seal staging,
release staging, unseal sealed, release stack. Before entry the adapter
checks all four user page-table levels and the complete supervisor mapping
covering the pool, both frame roles, frame bounds, distinctness, counts,
and exact code/stack contents. It checks CR3, CR0.WP, NX, supervisor root
identity and the supported paging configuration. Hardware-accessed/dirty
bits alone are ignored on present supervisor entries.

After ring-3 return, or on a rejected staged load, the inactive user
hierarchy is cleared **before** unsealing; each owned frame is released
through the proved transition, scrubbed by the allocator and checked.
The unrelated allocated frame in the boot test must be preserved.

## Proof and test evidence

Historical pinned Rattle theorem and verdict replay passed for all three
functions. Exact extracted code (104, 109 and 61 bytes) is audited,
pinned, assembled only after fresh candidate replay and checked again
in the final linked ELF64. The historical checker rejected all three
deliberately false implementations: active-context transition, writable
sealed supervisor alias, and duplicate code/stack IDs. New native tests
passed 6,561 ownership vectors, 257 flag vectors and 16,785,412 frame-pair
vectors. The historical allocator, scheduler, gate and IRET native tests,
loader test and RFX test also passed, using historical proof-derived
fixtures; final kernel link and Multiboot load checks passed.

Fresh Open Rattle replay and actual QEMU conformance were reported successful by the user on revision `2473893b5e7a7db931ecc723ae51e9d4fc463e2f`: 34 initial ring-3 entries, zero unexpected faults/timeouts at boot, two actual supervisor WP recoveries after interactive memtest, repeated RFX testing and all roles returned to zero. The VM shut down through the success port. This is user-reported evidence, not independent attestation. The build requires all previous proofs, exact machine identities,
negative cases and native tests plus the three new proofs and rejection
tests. The candidate Linux verdict is not executed.

The new boot test deliberately attempts a same-byte supervisor write to
a sealed code frame. It expects an actual protection page fault (vector
14, error 3, exact fault address and instruction), then narrowly resumes
at the next instruction. Unexpected exceptions still panic. It also
rejects inactive-table alias, foreign frame, writable code, executable
stack, user access to supervisor hierarchy, and premature/generic release.
No unapproved user instruction is run by these tests.

## Run

From the repository root with the previously built pinned candidate:

```sh
make -C rattleos/kernel memory17-run
# Build only, without QEMU:
make -C rattleos/kernel memory17-build
```

Use `memstats`, `memtest`, `run bounded 100 20 81`, `rfxtest`,
`memstats`, and `poweroff` in the guest. On successful conformance
the loader roles must return to zero, the deliberate supervisor WP fault
count increases once per memory test, the bounded result is 80, and
user faults/timeouts remain zero. Reports and hashes are in
`build/memory17-kernel-*/out/`.

## Remaining trust boundary

This establishes source-level contracts for three scalar decision functions
and checks exact machine bytes plus runtime observations; it does **not**
prove the C ownership ledger, page-table writes, TLB, privilege transitions
or hardware as a whole. No arbitrary address spaces, SMP, DMA, firmware
verification or adversarial ring-0 protection is claimed. Privileged
code can still modify page tables and the low kernel mapping remains
writable/executable. Only the controlled pool and fixed code/stack layout
are covered. Strict mode authorizes no existing package.
