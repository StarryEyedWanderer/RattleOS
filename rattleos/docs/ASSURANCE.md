# Assurance and evidence

**Development status:** Milestone 14 was demonstrated in an offline QEMU guest. On 2026-12-20 the user reported successful independent candidate bootstrap and all four restricted milestone 14.5 compatibility stages. The new standalone modular kernel also booted with the historical pinned toolchain; full candidate kernel qualification is pending.

Proofs are only valid for the stated definitions, hypotheses, machine target, toolchain and artifact identities. Tests can reveal bugs but cannot independently establish universal correctness.

## Claims registry

| ID | Evidence | Demonstrated scope | Explicitly not established |
|---|---|---|---|
| RCS-1 | Formal schema and reference theorem; [standard](rattleos-contract-standard.md) | 23 schema declarations; reference 64-bit resource-charge theorem with 12 postconditions and totality | General kernel effects/driver/resource contracts |
| RPK-1 | [Format and replay](rattleos-package-format.md) | Exact reference package re-proved, binary reproduced; 26 negative package tests | General package trust, remote attestation or signatures |
| Gate 12 | [Development admission](rattleos-admission-design.md) | Exact known reference leaves gated for ring-3; raw ELF, forged identity, insufficient grants rejected | General verified loader, strict admission of production packages |
| RFX-1 | [Direct object design](rattleos-freestanding-backend-design.md) | Three functions directly linked, reference verdict bytes cross-checked; 3,197 vectors with four calls per vector | General-purpose freestanding backend proof |
| RFX-P1 | [Machine proof design](rattleos-machine-proof-design.md), [AnTT source](../proofs/rattleos-rfx-p1.antt) | Fixed 83-byte image; all modeled inputs, finite all-path arithmetic/stack proof; QEMU gate conformance | Whole x86 ISA correspondence, asynchronous effects, verified boot, complete kernel proof |

RFX-P1 exact known image identity: `7fa86b189c684ed1099cbc4e32f0d184d12589194c7892748fa02fed11e9bc6d`.

Derived bounds for the composed `bounded` fixture: 21 instructions, 16 **additional** stack bytes, four modeled stack reads and three modeled writes. These are not a wall-clock deadline, peak system memory, or a bound on boot/interrupt/loader operations. The model assumes sequential execution, aligned valid memory, immutable code, and specific instruction semantics. It trusts AnTT's native natural-number extension. Eight deliberately false proofs are designed to be rejected and were reported rejected in authoring validation.

## Reproduction levels

| Evidence level | What it means |
|---|---|
| Static check | Source syntax, historical identity and fixed byte fixture are checked without running the toolchain |
| Proof replay | A specified theorem is rechecked with a named checker, dependencies and disclosed trust assumptions |
| Native/QEMU conformance | Selected vectors and denial cases ran in a named environment |
| Qualification | All relevant checks replayed, trust/model changes reviewed, identity policy independently approved |
| Production assurance | Not claimed |

The user reported the milestone 14 QEMU success-port result with 3,197 vectors at each of two placements and ten denied requests. That report is evidence of a lab run, not a reproducible signed or independently attested CI artifact.

## Open Rattle candidate compatibility

User-reported Linux-hosted run on 2026-12-20; not independently reproduced or attested here. Candidate revision: `4e520eef2f93859aea061e858b5d61e2b1b38e5c`; migration script revision: `cbf39b48fc0f66aaaf67d7e03cbe534047479ae2`.

| Check | Reported result |
|---|---|
| RCS-1 schema and negative controls | 23 declarations admitted, zero rejected/holes; required invalid controls rejected |
| RFX source proof and direct-object compatibility | Three functions, three relocations, 83 bytes; reference correspondence and full historical image digest matched |
| Exact-image proof and pinned dependencies | 94 declarations, 48 freshly checked dependencies, zero axioms/holes; eight negative proof fixtures exercised and rejected |
| Evidence record | All four stages passed; no candidate executable was run |

The candidate's object version header was `b742238308a7295c`. The candidate-only adapter pins this exact header and retains the historical linker and full RFX-P1 digest checks. The source revision completes the restricted compatibility probe; it does **not** establish a new production or kernel trust identity. Full kernel and package re-proving, negative suites, QEMU boot and trust/configuration review are required before updating pins. No new trust identity is accepted automatically.

## Evidence expected for new claims

Record source revision, executable digest, proof and checker identities, model/dependency hashes, build/run environment, exact contract and resource limits, replay results, negative tests and remaining assumptions. Review invalid proofs and insufficient grants as first-class test cases. Preserve historical evidence; if a claim is not independently checked, label it as reported or proposed.
