# Milestone 22 — SYS22 contract syscall ABI

RattleOS 0.0.16, offline x86-64 QEMU, development only. Builds on Device21
and the shared six-phase admission/mapping/reclamation path. The historical
and other candidate profiles are unchanged. Strict mode admits nothing.

## Contract

The single admitted new userspace fixture is an exact 20-byte shim (SHA-256
`3903221ba445a7f8df215bd68e6fcbcdcd3a8da076bc1d302d843d0e892ae014`).
It invokes the same syscall twice, with identical scalar inputs, and returns
the second response. The actual kernel records both responses. It receives
two frames (code RX and stack RW+NX), no heap, and one or two syscall credits
in addition to the inherited finite timer grant. Only the fixture can invoke
this ABI; previous charge and RFX leaves have no syscall authority.

| Number | Operation | Arguments | Success value |
|---|---|---|---|
| 1 | ABI version | both zero | 65536 (1.0) |
| 2 | Console byte | first 32..126, second zero | 1 |
| 3 | Remaining syscall credits | both zero | 0 or 1 after charging this call |

Capability 1 grants queries only. Capability 2 also grants console output.
Every attempted call with positive credits consumes one credit, even if
denied or I/O fails; zero credits yields an error without another charge.

| Signed result | Failure |
|---|---|
| -1 | Exhausted syscall credits |
| -2 | Unknown full-width syscall number |
| -3 | Invalid scalar argument |
| -4 | Missing console capability |
| -5 | Bounded UART poll or port failure |

No user pointer is dereferenced. No unrestricted syscall, raw port access,
arbitrary executable, filesystem syscall, process creation, or general
userspace runtime is introduced. Console output passes through Device21 and
at most 65,536 status samples per admitted byte; accepted OUT is not a
guarantee of external delivery. Already emitted bytes cannot be rolled back
if the invocation subsequently fails or times out.

## Evidence and limits

Four total Rattle functions (grant, route, reply, trace) cover 31 explicit
postconditions and are bound to exact 31-, 129-, 111-, and 36-byte leaves
in the linked kernel. The historical compiler accepted them and rejected
four deliberately incorrect implementations. AnTT checked the exact
20-byte shim's abstract decoded path, with 27 declarations and 46 freshly
checked dependencies, no axioms or holes, and the disclosed native natural
number extension. The two requests and continuation offsets (14 and 19)
are equal for arbitrary input values and even arbitrary syscall replies.
The model counts eight user instructions, one caller return-slot read and
zero writes, with no extra stack. Modified opcode and impossible
seven-instruction path variants were rejected. This is not a full x86
machine or SYSCALL/IRET theorem: syscall replies are abstract transitions,
and the C/assembly frame, privilege, hardware, and effect bridge remain
trusted and tested rather than verified end-to-end.

Local validation against historical proof-derived inputs passed 435,872
policy cases, 32,768 two-call sequences, actual C adapter synthetic-frame
checks (including 14 malformed-frame controls and replay/order negative
controls), a 65,536-sample UART failure test, 14 native regression suites
and linked-image/port-I/O/ELF audits. Fresh pinned candidate replays,
independent candidate-byte matching and live QEMU conformance remain
pending. The build fails closed if evidence differs. It records
`sys22-contract.json`, `sys22-image.json`, model reports, theorem/negative
logs, and inherited evidence in `build/sys22-kernel-*/out/`.

## Run

Power off any previous guest first; the same dedicated RFS-20 virtual
disk is exclusively locked while in use.

```sh
git pull --ff-only
make -C rattleos/kernel sys22-run
```

The default proof-worker count remains automatic. The build-only target
is `sys22-build`. In the guest:

```text
fsget 3
sysstats
syscall 1 0 1 2
syscall 3 0 1 2
syscall 2 65 1 2
syscall 2 65 2 1
syscall 4294967297 0 1 2
syscall 2 0 2 2
syscall 1 0 1 0
systest
sysstats
run bounded 100 20 81
memstats
poweroff
```

At first boot the eight live invocations should report 16 attempts,
14 charged, 3 console bytes (AAB), 8 errors, zero I/O errors, incomplete
runs, active contexts and live credits, plus seven pre-mapping denials.
The commands above should respectively return (65536,65536), (1,0),
(-4,-4), (1,-1) with one A, (-2,-2), (-3,-3), and deny the zero-credit
request before mapping. The repeated test must retain all invariants and
the old RFX program return 80. No outstanding loader roles or unexpected
user faults/timeouts are acceptable. Successful shutdown should print
the Milestone 22 boot/shutdown conformance result. These are acceptance
criteria, not claims of a guest run already performed.
