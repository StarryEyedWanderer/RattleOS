# Milestone 21 — checked device capabilities

RattleOS 0.0.15, development-only, one x86-64 vCPU, offline QEMU `pc`.
Inherits Trust19, RFS-20 and the mandatory exact-image user admission gate.
Uses the same dedicated primary-master IDE disk, not physical hardware.

## Port boundary

Every port access in the compiled C kernel is routed through an explicit
call-site device capability and a total Rattle policy, with full-width
arguments checked before conversion to the 16-bit port number. Only the
following grants exist (hexadecimal ports):

| Capability | Read 8-bit | Write 8-bit | Read/write 16-bit | Write 32-bit |
|---|---|---|---|---|
| COM1 UART | 3f8, 3fd | 3f8–3fc | — | — |
| 8259 PIC | 20, a0 | 20, 21, a0, a1 | — | — |
| 8254 PIT | — | 40, 43 | — | — |
| Primary IDE | 1f4, 1f5, 1f7, 3f6 | 1f2–1f7, 3f6 | 1f0 | — |
| I/O delay | — | 80 | — | — |
| QEMU debug exit | — | — | — | f4 |

Denied requests have no hardware effects; denied reads leave the output
unchanged. A violation at a normal driver call site is fail-stop. Serial
transmit and ATA status polling have a bounded sample count of 2,000,000
per wait, using the inherited exact Rattle saturating budget debit.
This is not a wall-time bound. User mode cannot perform port I/O; there
is no arbitrary-port shell command or new user syscall.

## ATA protocol

Three total source functions in [Rattle](proof/main.rt) and [AnTT](proof/Lib.antt)
have 14 postconditions. Exact source-derived leaf identities are checked
again after linking. The port policy is sound and complete relative to
the explicit allowlist. The ATA begin and event policies enforce:

- IDENTIFY (0xec) only before identification; read one sector (0x20)
  only after identification, LBA 0–64; write one sector (0x30) only
  once the lab disk is armed, LBA 1–64. Header sector zero cannot be
  written by this adapter.
- Exactly 256 16-bit words in the declared direction before a data-done
  transition. No wrong-direction, excess, early or interleaved transfer.
- Write completion must be followed by a distinct flush phase (0xe7)
  and observed flush completion; only then return idle/success.
- Device status errors, timeouts or failed transitions poison the
  transaction state; subsequent commands are denied, with no retry.
  An uncertain write is not reported as a successful commit.

The C implementation is the privileged observation/side-effect bridge.
The RFS-20 adapter still requires exact readback before reporting
a commit. Each completed transaction is accounted in actual words,
commands and flushes. Boot and repeat conformance check idle state,
zero outstanding word grants, integral sectors and command/flush counts.

## Evidence and limits

The historical pinned toolchain accepted all three source proofs,
rejected all three deliberately false variants, and produced exact
412-, 85- and 129-byte leaves. The authoring environment passed:

- 3,671,347 port policy vectors, 353,857 ATA begin vectors and
  17,555 event vectors (4,042,759 scalar inputs total).
- 41,000 mocked wrapper cases, with an allowed request causing exactly
  one expected hardware effect and a denied request causing none.
- Actual C ATA adapter with mocked register/device effects: identify,
  boundary read/write, complete 256-word transfers, flush, failure
  poisoning, denial of subsequent commands, and exactly 2,000,000
  status samples before a busy-device timeout.
- All 12 native regression suites, final kernel link, Multiboot and
  Trust19 layout check using historical proof-derived inputs.
- No disassembled port I/O instructions in the C object. Exactly five
  audited raw IN/OUT wrappers plus two inherited pre-C bootstrap
  failure-exit instructions in the linked ELF. An injected raw I/O
  instruction is detected by the audit.

The user subsequently reported the milestone 21 guest boot and live conformance: ten port/capability/width denials, exact transfer/flush sequencing, repeat devtest (20 cumulative denials), idle phase and zero remaining words, records 1 and 2 persisted after reboot, record 3 committed, RFX result 80, repeated IRQ test and zero outstanding loader roles. Shutdown was not included in the transcript. The build repeats the proofs and negative checks and refuses any changed leaf bytes.

The two pre-C emergency exits are explicit exceptions. The audit is a
linear disassembly and exact-byte check, not a privileged control-flow
proof or hardware correspondence proof. The C capability choices and
state observations, raw assembly, CPU/device semantics and toolchain
remain trusted; the port policy does not prove arbitrary register
values or full device behavior. There is no MMIO, DMA, virtio, SMP or
general driver model yet. Strict package admission remains deny-all.
Counters are observations, not a simultaneous snapshot or proof of
physical hardware behavior.

## Run

From the repository root, using the already pinned candidate:

```sh
make -C rattleos/kernel device21-run
# Build and replay without QEMU:
make -C rattleos/kernel device21-build
```

The same `build/storage20.img` is reused; do not delete it if you want
to retain records. Never attach a real disk. Proof replay uses available
host CPUs by default; the guest has one vCPU.

```text
fsget 1
fsget 2
devstats
devtest
devstats
fsput 3 Device21
fsget 3
run bounded 100 20 81
irqtest
memstats
poweroff
```

On the same disk after the reported milestone 20 run, slot 1 should
contain `Hello-RattleOS` and slot 2 should be empty at generation 2.
This checks cross-boot persistence. `devstats` should show ten initial
port denials, phase 0 and zero words left; `devtest` should deny ten
more invalid capability/width requests before any I/O, repeat the real
scratch-storage test and pass accounting. Slot 3 should commit and read
back; the bounded leaf should return 80. The inherited deliberate IRQ
timeout is expected, and all loader roles should return to zero.
Poweroff should use the existing success port.

Evidence is under `build/device21-kernel-*/out/`, including
`device21-contract.json`, `device21-io-audit.json`, and the inherited
kernel, storage and proof reports.
