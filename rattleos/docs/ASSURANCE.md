# Assurance and evidence

**Development status:** Milestone 14 was demonstrated in an offline QEMU guest. On 2026-12-20 the user reported successful independent candidate bootstrap and all four restricted milestone 14.5 compatibility stages. The new standalone modular kernel booted with both the historical pinned toolchain and a separate candidate development profile. The user reported candidate admission tests and a normal success-port shutdown. Trust/configuration review and independent reproduction remain pending.

Proofs are only valid for the stated definitions, hypotheses, machine target, toolchain and artifact identities. Tests can reveal bugs but cannot independently establish universal correctness.

## Claims registry

| ID | Evidence | Demonstrated scope | Explicitly not established |
|---|---|---|---|
| RCS-1 | Formal schema and reference theorem; [standard](rattleos-contract-standard.md) | 23 schema declarations; reference 64-bit resource-charge theorem with 12 postconditions and totality | General kernel effects/driver/resource contracts |
| RPK-1 | [Format and replay](rattleos-package-format.md) | Exact reference package re-proved, binary reproduced; 26 negative package tests | General package trust, remote attestation or signatures |
| Gate 12 | [Development admission](rattleos-admission-design.md) | Exact known reference leaves gated for ring-3; raw ELF, forged identity, insufficient grants rejected | General verified loader, strict admission of production packages |
| RFX-1 | [Direct object design](rattleos-freestanding-backend-design.md) | Three functions directly linked, reference verdict bytes cross-checked; 3,197 vectors with four calls per vector | General-purpose freestanding backend proof |
| RFX-P1 | [Machine proof design](rattleos-machine-proof-design.md), [AnTT source](../proofs/rattleos-rfx-p1.antt) | Fixed 83-byte image; all modeled inputs, finite all-path arithmetic/stack proof; QEMU gate conformance | Whole x86 ISA correspondence, asynchronous effects, verified boot, complete kernel proof |
| Loader 15 | [Phase contract and adapter](../kernel/loader/README.md) | Historical Rattle theorem (totality and four postconditions), rejected false implementation, pinned 34-byte leaf and native transition checks | Full machine-code refinement, truth of hardware observations, verified boot, global executable immutability, independent reproduction |
| RFX-2 / 16 | [Restricted target and ABI](../kernel/target/README.md) | Historical AnTT accepted alternate exact-image model (94 declarations, 48 dependencies), rejected corrupted relocation and 15-byte stack bound; Rattle ABI source theorem and false-implementation rejection; native tests and final linked image checks | General object-to-machine semantics, arbitrary program compilation, full hardware/loader refinement |
| Memory 17 | [Ownership and privilege foundation](../kernel/memory17/README.md) | Historical Rattle ownership, flags, and frame-pair total source theorems; three rejected false implementations; exact leaf and native/linked-image tests | Actual candidate replay/QEMU boot, formal privileged adapter, hardware, general address spaces or whole-kernel W^X |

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

The candidate's object version header was `b742238308a7295c`. The candidate-only adapter pins this exact header and retains the historical linker and full RFX-P1 digest checks. The source revision completes the restricted compatibility probe; it does **not** establish a new production or kernel trust identity. The separate candidate kernel profile extends this evidence; no new trust identity is accepted automatically.

### Candidate kernel conformance

User-reported run on 2026-12-20 using RattleOS revision `4d0018b3a0db1a1c7106420014e5c8478d8d5768`, pinned Open Rattle candidate `4e520eef2f93859aea061e858b5d61e2b1b38e5c` and `make -C rattleos/kernel candidate-run`. Build progression to QEMU and the success-port shutdown indicate the required fresh kernel/package proof replay, 26 negative package checks, three negative kernel proofs, five exact machine-leaf checks and five native test suites completed in that run. The guest reported allocator and preemption checks, ring-3 privilege setup, denial of strict/raw ELF/truncated/rehashed forgery/low-grant input before mapping, 14 gated leaf calls and successful frame reclamation. An interactive `run charge 100 20 30` returned status 0 and after=50, `gatetest` passed again, and `poweroff` produced `[PASS] Candidate kernel boot and shutdown conformance`.

The full artifact manifest is retained locally under `rattleos/kernel/build/candidate-kernel-*/out/evidence.json` by the builder; the reported terminal excerpt truncates the new package digest, so no complete candidate package identity is claimed here. This is a reported development conformance run, not independent attestation or a proof of the entire OS. The candidate Linux-target verdicts were not executed; previously audited matching leaf slices were executed in native tests and the offline guest. The historical build, strict deny-all behavior and trust policy remain unchanged. Trust/configuration review is required before accepting candidate identities outside the development profile.

## Loader foundation (milestone 15)

The new development profile requires candidate replay of the loader transition theorem, rejection of a false implementation, exact machine-leaf matching, native tests, and guest conformance without promoting any production identity. Authoring evidence: historical proof and negative proof passed; 263,475 native transition vectors plus ordered sequence, the historical four native kernel tests and final image identity/load checks passed using historical proof-derived payloads. User-reported `loader15-run` on revision `e5ea619f834a9bfdae129ca576d039d7cd48b853` reached QEMU, indicating successful required fresh candidate replay, exact leaf checks, four negative kernel proofs and six native suites. The boot log confirmed three staged failure injections denied before entry with rollback, all 14 initial calls following six phases, five admission denials, and no unexpected user faults or timeouts. Interactive `gatetest` and `run charge 100 20 30` passed; final statistics were 30 ring-3 entries, 30 executable mappings, 13 denials, 0 unexpected faults and 0 timeouts. The guest exited via the success port and both candidate and milestone 15 conformance PASS messages were reported. This is user-reported development evidence, not independent attestation. The changed automatic proof-worker setting is not yet covered by that run. The source theorem only constrains phase transitions conditional on the trusted C evidence bit. The privileged adapter, bootstrap, supervisor writable identity mapping, firmware, hardware and toolchain remain in the trust boundary. See the [loader design](../kernel/loader/README.md).

## Freestanding target integration (milestone 16)

RFX-2 integrates the original direct-object call graph and a second layout with the helper offsets swapped (rel32 call displacements 26 and 30 rather than 42 and 14). The new exact-image model is separately checked; the original semantics and proof bodies are reused with the actual alternate bytes and relative targets. With historical pinned tools, the alternate model admitted 94 declarations, checked 48 pinned dependency modules with zero axioms/holes, and rejected corrupted relocation and impossible 15-byte stack claims. The new total Rattle ABI grant theorem passed and a false implementation was rejected; its exact audited 46-byte machine leaf is pinned. Native authoring checks passed 248,832 resource-grant vectors, 204,394 calls over both direct-object layouts, historical allocator/scheduler/gate/IRET and loader tests, final ELF and Multiboot load-segment checks. The user-reported milestone 16 run on revision `ce52c9ea00c3a2c8f1adab8d682ecf5b69eed5e7` reached QEMU, passed the 11 RFX denials, three rollback injections and 20 gated RFX calls over both layouts. Interactive bounded calls and `rfxtest` passed; final statistics were 57 executable mappings, 57 ring-3 entries, 36 denials, zero unexpected faults and timeouts. The success-port shutdown and milestone 16 conformance PASS were reported (not independently attested). The runtime uses static exact identities checked by trusted C, the existing admission and loader transition leaves, a new R15 floor entry adapter and post-return observations. It does not establish an arbitrary verified loader, global immutability, actual hardware instruction budgets, or general source-to-machine correspondence; the model is sequential and the privileged/hardware layers remain trusted. No production authorization is granted.

## Memory and privilege foundation (milestone 17)

The historical pinned toolchain proved three total policy functions (12 postconditions in total), and rejected implementations accepting active context, allowing a writable sealed alias or accepting duplicate frame IDs. Their 104-, 109- and 61-byte machine-code slices are pinned and final linked code is checked for exact identity. Native authoring tests passed 6,561 owner cases, 257 flag cases and 16,785,412 pair cases as well as prior allocator/scheduler/gate/IRET, loader and RFX tests using historical proof-derived inputs. The final kernel ELF and Multiboot segment checks passed. The adapter splits the physical pool into 4 KiB NX supervisor aliases, lowers a code alias to RO before ring-3 RX entry, clears the inactive user hierarchy before reverting permissions, and verifies scrubbing, with a deliberate supervisor WP page-fault test. The actual candidate replay and QEMU conformance of this profile remain pending; no actual hardware fault test has yet been observed. The scalar source proofs, exact bytes and runtime checks do not prove the C ownership ledger, mapping effects or all CPU privilege transitions. Kernel low memory remains RWX, privileged code is trusted, and this model covers only the fixed pool and one vCPU; no DMA/SMP or production admission. See [memory profile](../kernel/memory17/README.md).

## Evidence expected for new claims

Record source revision, executable digest, proof and checker identities, model/dependency hashes, build/run environment, exact contract and resource limits, replay results, negative tests and remaining assumptions. Review invalid proofs and insufficient grants as first-class test cases. Preserve historical evidence; if a claim is not independently checked, label it as reported or proposed.
