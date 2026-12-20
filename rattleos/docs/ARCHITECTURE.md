# Architecture

RattleOS is evolving from a collection of independent conformance labs into a proof-gated OS. A successful later lab does not automatically integrate every earlier subsystem. The current codebase is organized around explicit interfaces rather than claiming that a general-purpose verified kernel already exists.

## Historical development paths

| Path | Role |
|---|---|
| Milestones 3–6 | Linux and BusyBox as a development environment for resource policy and virtual storage |
| Milestones 7–10A | Standalone Multiboot guest, allocator, scheduler, privilege boundaries and limited Linux ABI experiment |
| Milestones 10B–12 | RCS-1 contract schema and RPK-1 package replay; a separate fail-closed ring-3 development admission policy |
| Milestones 13–14 | Direct object extraction/linking and exact-image machine semantics; stand-alone offline QEMU conformance harness |
| Milestone 14.5 | Qualification of an independent community compiler before any trust-policy update |

## Intended execution pipeline

```mermaid
flowchart TD
    A[Rattle source + contract] --> B[AnTT and compiler proof replay]
    B --> C[Target/model and artifact identity]
    C --> D[RPK package + proof profile]
    D --> E[Loader / gate]
    F[Local trust policy + resource grant] --> E
    E -->|Admit| G[Immutable executable mapping]
    G --> H[Bounded execution]
    H --> I[Declared success or failure]
    E -->|Reject| J[No executable mapping]
```

Only limited reference paths are implemented. General verified loader composition, immutable mappings, interrupt semantics, and hardware refinement are future work.

### Contract layer (RCS-1)

Defines the proposed required evidence for functional outcomes, failure outcomes, resource budgets and prefix invariants. The reference case models a bounded charge. A contract must also be appropriate to the task; a valid proof of an inadequate contract is not enough.

### Package layer (RPK-1)

Connects toolchain, source, proof, logic, package, target and executable identity. The reference profile replays the source theorem and reproduces exact executable bytes. It is development-only, not a general third-party package admission format.

### Machine layer (RFX-1 / RFX-P1)

RFX-1 links selected directly emitted object functions and checks their correspondence with a Linux-target reference verdict. RFX-P1 independently models a fixed 83-byte result and proves specific functional and resource bounds. Its trusted restricted instruction model is not a refinement proof against the entire real processor. The QEMU image validates two placements and negative grant/identity cases.

## Trust boundaries

- Development host and build tools, QEMU/firmware, root of trust and unverified boot/assembly glue.
- AnTT implementation/native arithmetic and Rattle frontend assumptions.
- Restricted ISA model and its correspondence to hardware.
- The admission wrapper and physical memory mappings beyond the narrow fixture.
- Any I/O, fault recovery, timing, interrupts and concurrency not explicitly modeled.

See [ASSURANCE.md](ASSURANCE.md) for the evidence and remaining gaps. The project's intended rule is fail closed: unknown models, identities or requirements may never be silently accepted.
