# RattleOS

**An experimental operating system designed around machine-checked contracts.**

RattleOS explores a fail-closed operating system in which programs must provide evidence of their intended behavior, failure conditions, effects and resource requirements before they can execute. It builds on the Rattle language and AnTT proof assistant.

| Project status | Target | Current focus |
|---|---|---|
| Research prototype | x86-64 / QEMU | Milestone 22 — contract syscall foundation; fresh candidate/QEMU conformance pending |

> **Not production-ready.** The kernel as a whole is not formally verified. Current proofs cover specific components and restricted machine models. Do not install on physical hardware or run untrusted software in this lab.

## Explore the project

- [Build the standalone kernel](rattleos/kernel/README.md)
- [Milestone 15 loader foundation](rattleos/kernel/loader/README.md)
- [Milestone 16 freestanding target and ABI](rattleos/kernel/target/README.md)
- [Milestone 17 memory ownership and privilege](rattleos/kernel/memory17/README.md)
- [Milestone 18 interrupt and scheduler foundation](rattleos/kernel/sched18/README.md)
- [Milestone 19 kernel trust foundation](rattleos/kernel/trust19/README.md)
- [Milestone 20 persistent record store](rattleos/kernel/storage20/README.md)
- [Milestone 21 checked device capabilities](rattleos/kernel/device21/README.md)
- [Milestone 22 contract syscall ABI](rattleos/kernel/sys22/README.md)
- [Reproduce the historical experiments](rattleos/README.md)
- [Roadmap and acceptance criteria](rattleos/ROADMAP.md)
- [Architecture and verification boundaries](rattleos/docs/ARCHITECTURE.md)
- [Assurance claims and evidence](rattleos/docs/ASSURANCE.md)
- [Historical milestone scripts](rattleos/milestones/)
- [Contribution guidelines](CONTRIBUTING.md) · [Security and soundness](SECURITY.md)

## What makes RattleOS different?

The objective is not simply to run programs written in Rattle. It is to make **proof and resource contracts a mandatory part of executable admission**, refusing code when the evidence is missing, inconsistent, or outside the supported model.

```mermaid
flowchart LR
    S[Source + contracts] --> P[Proof checking]
    P --> I[Bind proof to code identity]
    I --> G{Admission policy}
    G -->|Qualified grant| X[Execute restricted code]
    G -->|Missing or invalid evidence| D[Deny execution]
```

This is the intended system architecture. The development labs validate parts of the flow, not a general verified implementation of the entire pipeline.

## Demonstrated results

| Milestone | Result |
|---|---|
| 7–9 | Independent freestanding guest, page allocator, timer interrupts and preemptive scheduling |
| 10A | Ring-3 isolation, limited Linux ABI, user exceptions and timer-budget termination (historical lab) |
| 10B–12 | RCS-1 resource/behavior contract schema, RPK-1 proof-carrying package and restricted ring-3 admission gate |
| 13 | RFX-1 direct-object freestanding image, including inter-function calls |
| 14 | Exact 83-byte RFX-P1 machine-image proof; 3,197 QEMU test vectors at each of two placements and ten rejected requests |
| 15 | User-reported candidate replay and QEMU success; three injected loader failures denied before execution; 30 completed ring-3 entries, zero unexpected faults or timeouts |
| 16 | User-reported candidate replay and QEMU success; both exact RFX layouts, 57 ring-3 entries, 36 denials, zero unexpected faults or timeouts |
| 17 | User-reported candidate replay and QEMU success; actual supervisor write-protection fault recovered twice, 3,584 split NX aliases, zero outstanding loader roles, repeated RFX tests and success-port shutdown |
| 18 | User-reported candidate replay and QEMU success; actual PIT grants expired exactly, a deliberate ring-3 timeout reclaimed frames, repeat IRQ test and normal shutdown |
| 19 | User-reported candidate replay and QEMU success; protected kernel regions and removed bootstrap aliases, repeated WP/NX probes (4/2), zero unexpected user faults, normal shutdown |
| 20 | User-reported candidate replay and QEMU success; live IDE write/flush/readback, inactive-copy recovery, tombstone, out-of-range denial, repeated scratch test and clean shutdown; cross-boot read confirmed in milestone 21 |
| 21 | User-reported QEMU live conformance; device cap/width/port denials, exact ATA phases, repeated tests, persistent records across boot; shutdown not shown |

The milestone 14 model establishes a **21-instruction ceiling**, **16 extra stack bytes**, at most four modeled data reads and three writes for the composed fixture. The model covers a limited sequential instruction subset, under explicit assumptions. Test results, source-level proofs and whole-system guarantees are distinct; see [assurance details](rattleos/docs/ASSURANCE.md).

## Get started

```bash
git clone https://github.com/StarryEyedWanderer/RattleOS.git
cd RattleOS
make -C rattleos/kernel check
```

For the standalone development kernel, with the pinned historical compiler and dependencies already installed:

```bash
make -C rattleos/kernel run
```

The static repository check verifies source syntax, historical script digests, the exact RFX-P1 fixture identity and equivalence of the newly extracted modular kernel to milestone 12. It does **not** build the compiler, prove the kernel, or run a VM. Full lab reproduction requires a compatible pinned toolchain and Linux host dependencies; start with the [build guide](rattleos/README.md).

The pinned Open Rattle candidate completed independent bootstrap, restricted compatibility probes, separate kernel/package proof replay and offline QEMU boot/shutdown in user-reported runs. The candidate build preserves the exact historical executable leaves and remains development-only. Trust review and independent reproduction remain before replacing historical pins.

For the new development loader foundation, using the same pinned candidate checkout:

```bash
make -C rattleos/kernel loader15-run
```

Candidate proof replay defaults to all CPUs available to the host process; set `RATTLE_THREADS=12` before the command to reduce memory pressure. The guest remains one vCPU. This adds a total Rattle phase-transition theorem and an audited exact machine leaf to the actual loader path; the full privileged adapter and boot chain are not formally verified. See the [loader contract and evidence](rattleos/kernel/loader/README.md).

The new RFX-2 target integrates the three-function direct-object program into the actual loader, with two distinct exact linked images and explicit ABI grants. Historical source/alternate machine proofs, negative controls, native calls and final-image checks passed locally; the user subsequently reported successful candidate replay and QEMU conformance.

```bash
make -C rattleos/kernel target16-run
```

See the [target contract and evidence](rattleos/kernel/target/README.md). This remains a restricted embedded program profile, not general Rattle userspace compilation.

The milestone 17 profile adds three proved memory policy leaves, distinct code/stack ownership, per-page supervisor NX and sealed-code read-only aliases, and a deliberate hardware write-protection test. Local source proof, three negative proofs, native tests and kernel linking passed with historical inputs. Fresh candidate replay and QEMU conformance were subsequently reported successful by the user.

```bash
make -C rattleos/kernel memory17-run
```

See [memory and privilege foundation](rattleos/kernel/memory17/README.md). The complete kernel and hardware remain unverified; the scope is the fixed physical pool and two-frame loader, one vCPU.

The milestone 18 profile adds proved finite worker grants, saturating tick debits and interrupt routing to the actual kernel. Native tests and historical source proof/negative controls passed; the user subsequently reported successful candidate replay and actual QEMU budget and recovery tests.

```bash
make -C rattleos/kernel irq18-run
```

See [interrupt and scheduling foundation](rattleos/kernel/sched18/README.md). The grants bound serviced timer interrupts, not wall time or a full CPU/concurrency theorem.

The milestone 19 profile adds three proved kernel permission and boot-boundary decisions, page-aligned RX/RO+NX/RW+NX mappings before scheduling, removal of unused bootstrap aliases, and deliberate hardware protection probes. Historical proof, negative controls, native tests and final link passed locally; the user subsequently reported successful candidate replay, repeated WP/NX hardware probes and QEMU shutdown.

```bash
make -C rattleos/kernel trust19-run
```

See the [kernel trust foundation](rattleos/kernel/trust19/README.md). The boot chain before sealing and privileged adapter remain trusted; this is not a whole-kernel proof.

Milestone 20 adds a dedicated persistent disk with two-copy record recovery, bounded generation and sector contracts, tombstones, and disk flush/readback. Historical source proof, negative controls, native fault-injection and final kernel link passed locally; the user subsequently reported successful candidate replay, live IDE conformance, interactive commits and tombstones, repeated scratch tests and clean shutdown. A separate reboot read was subsequently reported successful in milestone 21.

```bash
make -C rattleos/kernel storage20-run
```

See the [storage contract and test instructions](rattleos/kernel/storage20/README.md). The new profile uses a dedicated 1 MiB lab disk, not real disks; it is not a general verified filesystem.

Milestone 21 adds three total device-port and ATA protocol proofs, explicit call-site capabilities, bounded polling, and an exact linked I/O audit. Historical proof replay, native mocked-device and final-image checks passed; live device conformance and cross-boot persistence were subsequently reported successful.

```bash
make -C rattleos/kernel device21-run
```

See the [device contract and test instructions](rattleos/kernel/device21/README.md). The profile reuses the RFS-20 lab disk. It is not a complete hardware or driver proof.

Milestone 22 adds a bounded native syscall ABI for one exact machine-modeled userspace fixture, four total Rattle policies, explicit success/error codes, capability-gated console output and finite syscall credits. Historical proof and local native/link tests passed; fresh candidate and live QEMU verification remain pending.

```sh
make -C rattleos/kernel sys22-run
```

See [SYS22 contract and test instructions](rattleos/kernel/sys22/README.md). No arbitrary code or strict-mode authorization is added.

## Repository layout

| Path | Purpose |
|---|---|
| `rattleos/kernel/` | Live standalone kernel, subsystem source, proofs, build and tests |
| `rattleos/docs/` | OS architecture, assurance boundaries and specifications |
| `rattleos/milestones/` | Preserved historical build/boot scripts and identity manifest |
| `rattleos/proofs/` | Demo and exact-machine-image AnTT proof sources |
| `rattleos/tools/` | Reproduction and migration utilities |
| `rattleos/tests/` | Static repository integrity checks |
| `rattle/`, `antt/`, `x86-model/`, `arm64-model/` | Preserved language, proof checker, processor models and compiler dependencies |

Only OS research and its toolchain are in the active tree. Unrelated upstream web/cloud libraries, website, project-management files and automation are available in a [historical reference branch](https://github.com/StarryEyedWanderer/RattleOS/tree/archive/pre-os-cleanup-2026-12-20). See [UPSTREAM.md](UPSTREAM.md) for the exact boundary and recovery instructions.

## Upstream and license

RattleOS is an independent project forked from [Open Rattle](https://github.com/openrattleorg/rattle), which is based on [Anthropic Rattle](https://github.com/anthropics/rattle). We preserve their history, [original documentation](https://github.com/StarryEyedWanderer/RattleOS/blob/cbd7943285c3ff3d7109b1c7038c316fc2039a63/README.open-rattle.md), [license](LICENSE) and [notices](NOTICE). Apache-2.0 applies except where a more specific license or notice states otherwise. RattleOS is not affiliated with or endorsed by those projects.

Contributions, including AI-assisted work with clear disclosure, are welcome through focused pull requests. Please review the [contributing guide](CONTRIBUTING.md) before submitting changes to proofs or the trusted computing base.
