# Milestone 18 — interrupt and scheduling foundation

Development-only, single x86-64 vCPU. Extends milestone 17 without changing
the historical, candidate, loader15, target16 or memory17 profiles. Milestone
17 user-reported QEMU conformance included both actual supervisor
write-protection probes, empty loader ownership after execution, repeated
RFX conformance and success-port shutdown.

## Checked decisions

Three total Rattle functions ([source](proof/main.rt), [AnTT proof](proof/Lib.antt))
govern the actual kernel path:

| Decision | Contract |
|---|---|
| worker_grant | Only worker 1 or 2, 1–1000 serviced PIT ticks; invalid grant returns zero |
| budget_after | Exact one-tick decrement of positive grants, saturation at zero, no underflow |
| route | Full-width interrupt vector and observed frame/context: privilege-specific allowed actions only; invalid context is fatal |

The earlier proved round-robin selector is retained and composed with the
new grant/debit decisions; the adapter checks that every ready worker has a
positive budget and that expired workers are never selected. The shell is
privileged and unmetered. A worker start is an explicit new grant (a
renewal replaces the remaining grant); stop revokes it. Both kernel worker
and ring-3 timer IRQ paths debit via the same exact Rattle leaf. A worker
with zero remaining ticks is paused automatically before the next context
switch. The fixed ring-3 watchdog grant is 100 serviced PIT ticks, except
the conformance-only one-tick grant. This is **not** a proof of CPU
instructions, elapsed wall time, asynchronous hardware delivery, or
aggregate scheduling fairness for arbitrary processes.

The interrupt classifier consumes a trusted observation that frame and
context are valid. The C adapter checks kernel stack bounds, saved stack
pointer, selectors, flags, stack guards, IRQ-disabled context and active
user CR3/context. It routes actual kernel and ring-3 IRQs through the verified
classifier. The existing exact supervisor WP probe is split into an
observation and an effect: only an approved route may resume it. Normal
ring-3 return still requires the exact sentinel-fault evidence. Other user
exceptions deny a result and reclaim memory; unexpected kernel faults
remain fatal. The proof does not establish C/assembly observation
correctness, hardware privilege transitions or asynchronous execution
semantics.

## Evidence

The historical pinned Rattle toolchain accepted all three total source
theorems and generated exact 32-, 16-, and 135-byte leaves. The checker
rejected three changed implementations: grant to shell slot 0, increasing
a zero budget, and treating a ring-3 return as supervisor WP recovery.
Native tests checked 6,018 grant inputs, 66,560 debit inputs, 24,960
interrupt routing inputs (including wide vectors and invalid contexts),
and 4,225 composed schedules with worker grant pairs 0–64. Native tests
and final kernel link/ELF and Multiboot segment checks passed with
historical proof-derived inputs. Previous allocator, scheduler, gate,
IRET, loader, RFX and memory17 native tests passed. Machine bytes must be
reproduced by fresh candidate replay and match the final kernel symbols.
No unproved candidate Linux ELF is executed.

QEMU is not available in the authoring environment. The new live tests
must pass on the user's host:

- Inactive saved-frame negative controls for cross-stack frame, incorrect
  selector, invalid stack pointer and IOPL bits.
- Two actual worker grants of 3 and 5 serviced PIT ticks; exact exhaustion,
  no continued execution after expiration, and one-tick regrant.
- The already admitted exact RFX leaf receives an intentionally pending
  real PIT IRQ with a conformance-only grant of one tick. The test waits
  for PIC IRR with IRQs disabled before IRETQ. If the leaf returns before
  IRQ delivery, at most eight gated attempts are made; a failed observation
  or missed timeout fails conformance. The intended timeout must return
  no result, reclaim both frames and leave the shell able to run the next
  normally admitted exact leaf. No new user spin-loop or unproved user
  instruction is admitted. This test depends on actual interrupt delivery.
- Inherited admission, loader, memory and RFX checks still run.

The expected timeout is included in the existing user timeout counter.
`irqstats` reports intentional timeouts separately; one is expected at
successful boot and one more per successful interactive `irqtest`.
Unexpected user faults/timeouts are not acceptable. Strict mode still
denies every current package, including the user timeout test.

## Run

```sh
make -C rattleos/kernel irq18-run
# Or build only:
make -C rattleos/kernel irq18-build
```

In the guest (the old `start ID` command now grants 100 serviced ticks):

```text
irqstats
runfor 1 3
runfor 2 5
sleep 1000
irqstats
jobs
runfor 1 1001
irqtest
run bounded 100 20 81
memstats
userstats
poweroff
```

The oversized grant is denied. Both worker budgets should be zero after
the wait. `irqtest` requires workers paused (use `stop 1`, `stop 2`).
The bounded result is 80. Owner roles must return to zero. Reports use
`build/irq18-kernel-*/out/`. Automatic host thread count is unchanged.

## Remaining trust

This is a restricted OS foundation, not whole-kernel formal verification.
The three source-level theorems, old scheduling proof, exact leaf checks
and native composition tests do not prove the complete scheduler's
concurrency/fairness, actual elapsed time, machine-level hardware
correspondence, interrupt assembly, unrestricted process semantics or
multicore execution. The kernel C/assembly, PIC/PIT, CPU, QEMU and toolchain
remain trusted. No production profile is authorized.


## User-reported conformance

The user subsequently reported a successful fresh candidate run: exactly 35 returns and one intentional timeout at boot, no user faults, two PIT debits; additional 3/5-tick worker grants expired, `irqtest` repeated successfully, the bounded leaf returned 80, all loader roles were zero, and `poweroff` reached the success port. The original authoring environment did not independently run QEMU.
