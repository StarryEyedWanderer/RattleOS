# Milestone 15 — loader foundation (0.0.9)

Development-only, one-vCPU x86-64 QEMU. The historical kernel and candidate
runtime are unchanged. The separate loader profile must replay the pinned
Open Rattle candidate and pass the existing package, machine-image and
native suites before booting.

```sh
make -C rattleos/kernel loader15-run
# Build and replay without starting QEMU:
make -C rattleos/kernel loader15-build
```

The candidate build now defaults to all host CPUs available under the process
CPU affinity. Set `RATTLE_THREADS=12` (or another positive integer) to reduce
memory pressure, or `RATTLE_THREADS=auto` to select the default. This controls
Rattle and AnTT worker counts, not QEMU vCPUs. The exact-byte and proof checks
are unchanged; a mismatch at a higher worker count still fails the build.

The new composition root selects the loader runtime instead of the old
ring-3 runner. It accepts only the previously supported exact reference
package and its two scalar leaves; strict mode still denies all packages.
There is no general ELF loader, unchecked compatibility path, toolchain
promotion, or new supported userspace API.

## Contract and adapter

`proof/main.rt` and `proof/Lib.antt` prove totality and four postconditions of
`advance` for every 32-bit input: range, failure on evidence other than one,
soundness and completeness. A nonzero result can only be the next phase,
with evidence exactly one, from a phase less than six. A failed transition
poisons the C transaction so it cannot be retried or advanced.

| Phase | Trusted observation/effect |
|---|---|
| 0 Idle | Long mode, paging, WP, NXE, SCE, expected kernel CR3 and CS; interrupts disabled, no active user, empty inactive user tables |
| 1 Admitted | Exact package and leaf, development authority, two available frames and valid slice bounds |
| 2 Staged | Distinct allocator-owned code and stack frames; exact inactive hierarchy; RW+NX user mappings; full copied and zero-filled page contents |
| 3 Seal authorized | Recheck staging before replacing the inactive code PTE with RX |
| 4 Entry authorized | Recheck actual RX code, RW+NX stack, absence of other user-page mappings, byte contents, package identity and kernel context before any ring-3 entry |
| 5 Returned | Expected inactive kernel context and restored SS |
| 6 Reclaimed | Frames released, all inactive tables cleared, allocated-frame count restored |

Only successful leaf completion after phase six returns a result. A rejected
staging/sealing/entry observation rolls back before activating the user CR3;
invalid kernel return or reclamation halts. Boot tests inject wrong copied
bytes, a writable/non-executable alias and an unsuccessful executable seal
in the inactive hierarchy. They require no entry or committed executable
mapping, unchanged caller result, and full reclamation. The original five
admission denial cases and 14 successful ring-3 calls must also pass.

## Evidence and limits

- The historical pinned compiler checked the transition source theorem and
  generated a verified 34-byte x86-64 leaf. The independently reviewed
  register-only instructions (apart from the ABI return) are pinned by
  SHA-256 `6e0f84195f202a280d107f0b2534e2b3f39148d95aa5fa4f35d5b99f05dd8319`.
- A deliberately incorrect implementation was rejected by the historical
  prover with three counterexamples and no theorem emitted.
- The candidate must independently re-prove that source, reject a false
  implementation, emit the exact same bytes with compiler fallback disabled,
  and preserve those bytes in the linked image/Multiboot load segments.
- A local native run passed 263,475 input vectors, the ordered six-phase
  sequence, and the prior four native kernel suites using historical
  proof-derived payloads. The final image linked and passed identity/load
  checks. The user subsequently reported fresh candidate replay and QEMU
  conformance under revision `e5ea619f834a9bfdae129ca576d039d7cd48b853`.
  Three injected loader failures were denied and rolled back, all 14 boot
  calls followed the six phases, an interactive `gatetest` passed, and
  `run charge 100 20 30` returned status 0 and after=50. Final stats: 30
  ring-3 entries, 13 denials, 0 unexpected faults, 0 timeouts; success-port
  shutdown. This is user-reported evidence, not independent attestation.
  Replay with the new automatic worker-count setting remains to be exercised.
- The theorem governs phase transitions given an evidence bit. It does
  **not** prove that the C adapter's observations faithfully model hardware,
  that the entire machine-code implementation is formally refined to the
  theorem, or that all privileged kernel paths obey it. The pinned machine
  leaf is separate identity/audit evidence, not an RFX-P1 machine theorem.
- Root of trust: current AnTT/Rattle/checker and logic dependencies, host
  compiler/linker/build scripts, QEMU/CPU/memory/firmware, Multiboot and
  existing bootstrap/privileged C/assembly. The boot checks are runtime
  observations, not signed or measured boot. The supervisor identity map
  retains a writable alias; this profile checks user W^X and absence of
  other user aliases, not global physical immutability. No concurrent CPUs,
  DMA, hostile kernel/firmware or real-device support is assumed.

The milestone is a loader foundation, not a completed verified boot chain.
Further work must model hardware page tables, constrain privileged writes,
prove the adapter/entry/return paths and establish a qualified boot root.
Successful replay/boot remains development evidence only. The build saves
artifacts and evidence under ignored `build/loader15-kernel-*/out/`.
