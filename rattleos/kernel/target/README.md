# Milestone 16 — RFX-2 freestanding target integration (0.0.10)

**Development only.** This profile brings the RFX-1/P1 scalar call graph
into the actual single-vCPU standalone kernel. It does not authorize arbitrary
Rattle programs, ELF, external packages, general object files or a production
trust policy. Previous kernel targets remain available unchanged.

```sh
make -C rattleos/kernel target16-run
# Rebuild/replay without running QEMU:
make -C rattleos/kernel target16-build
# Optional host RAM pressure control:
RATTLE_THREADS=12 make -C rattleos/kernel target16-run
```

The build must freshly replay the entire pinned Open Rattle candidate migration,
kernel and independent package suites. It additionally replays the loader
transition proof and a new total Rattle ABI-grant function (three postconditions
and an explicit failure branch). It refuses changed exact code bytes, incorrect
proofs, missing evidence, and unsupported profiles. No candidate Linux verdict
is executed. Host-only worker selection respects CPU affinity; the guest is
still offline with one vCPU.

## Direct-object images and machine proof

The same source-level proved program computes
`min(saturating_sub(limit, used), request)` over unsigned 64-bit inputs.
The historical direct-object linker validates the reachable acyclic graph,
reference-verdict function correspondence, relocation encodings and object
header. The new restricted layout pass applies the original checked
relocation routine to the *object* code bytes with alternate offsets; it
does not copy code from a linked Linux ELF. Only two exact 83-byte images
are supported:

| Function | Layout A | Layout B |
|---|---:|---:|
| bounded | 0 | 0 |
| lower | 48 | 64 |
| remaining | 64 | 48 |
| overflow trap | 80 | 80 |
| call-to-remaining rel32 | 42 | 26 |
| call-to-lower rel32 | 14 | 30 |

A: `7fa86b189c684ed1099cbc4e32f0d184d12589194c7892748fa02fed11e9bc6d`

B: `63f0e3a5b5f368d7ebf977c3590d757e58d4e5a81a24100a4c364495e53970cd`

The exact original model source and output are pinned. The second model
uses the actual alternate byte list, updated encoded displacements and
relative PC transitions, and the relocated decode equalities and helper
entry PCs. All original proof bodies, safety and functional contracts
remain; AnTT must recheck 94 declarations and the same 48 pinned dependency
modules with no axioms or holes. The model depends on the disclosed native
natural-number extension. Two distinct negative proofs must reject a
corrupted call displacement and an impossible 15-byte stack bound.

The new model thus extends the proof to a genuinely different linked image
of the same three-function program, not just a different address for
unchanged machine bytes. It is not a general theorem about arbitrary
relocation, compiler correctness, or parsing of arbitrary objects.

## Restricted ABI and loader

| Resource/effect | Contract |
|---|---|
| Inputs / result | RDI, RSI, RDX / RAX; unsigned 64-bit scalars |
| Memory reservation | Exactly two allocated 4096-byte frames, code and stack |
| Code | RW+NX staging, exact contents and one RX user mapping on entry |
| Stack | RW+NX page; aligned entry RSP and R15 fixed at entry RSP minus 16 |
| Extra stack budget | Exactly 16 bytes, not counting the caller return slot |
| Modeled instructions | At most 21 for the bounded entry |
| Modeled data stack accesses | At most 4 reads and 3 writes, not counting instruction fetches |
| Heap / external authority | Zero heap; no syscalls, device I/O or other mappings |

The new Rattle gate's total `qualify` contract allows exactly the specified
stack grant, sufficient instruction/read/write grants, and zero heap. It
is pinned to the reviewed 46-byte leaf
`a965cf959e8ff513514309aca5e4ada9594745a1ed83786def459586e34ac526`.
The existing Rattle admission leaf additionally requires the development
mode, exact SHA-256 image identity and adequate frames. In strict mode all
requests are denied, including both RFX images.

Both old resource-reference leaves and RFX images enter through the same
six-phase loader transaction in this composition. The actual inactive
code and stack mapping/contents are checked twice before entry; the RFX
entry assembly initializes R15 before activating the CR3. After a normal
return, the adapter additionally checks the exact code bytes, untouched
stack outside the two allowed additional words, sentinel, and expected
scalar result. Full reclamation precedes returning a value. Faults and
timeouts use the existing user-exception handling and return no result.

The machine model's bounds are *static* sequential bounds, not actual
hardware instruction counts, wall-clock limits, or hardware protection of
a 16-byte subregion of the stack page. Asynchronous interrupt entry/return,
privileged page-table effects, firmware, DMA, CPU/memory correspondence
and the supervisor writable identity map remain in the trust boundary.
Only user W^X and the absence of other user aliases are checked. No
standalone RFX package format or general verifier is supplied; the host
builder qualifies the two embedded exact images by replay and pins, and
the runtime consumes their approved identities. Raw ELF is still denied.

## Conformance and use

At boot, in addition to the previous loader and RPK checks:

- Eleven rejected requests: strict mode, insufficient frames, truncation,
  relocation tamper, wrong image identity, unknown selector and insufficient
  stack, instruction, read, write or heap/effect grant. No executable
  mapping is committed or entered.
- Three inactive-table staging fault injections must roll back.
- Twenty ring-3 calls (ten boundary vectors for each of the two layouts)
  must pass the six phases and return the exact scalar result, with restored
  frame count, no unexpected faults or timeouts.

In the guest:

```text
run bounded 100 20 81
run bounded2 100 20 81
run bounded2 100 101 10
rfxstats
rfxtest
run charge 100 20 30
userstats
poweroff
```

Expected results: `bounded=80` for both first calls and `bounded=0` for
the third. To exercise the irreversible strict lock before shutdown, type
`strict` and then either bounded command: it must be denied.

Authoring validation with the **historical** pinned compiler/checker:
the new ABI source theorem and deliberately false implementation rejection
passed; the alternate exact-image AnTT proof accepted all 94 declarations,
checked all 48 pinned dependency modules and rejected both negative models.
Native checks passed 248,832 grant vectors and 204,394 exact-image calls at
two distinct aligned native addresses, plus the previous four kernel native
suites and loader test (historical proof-derived inputs). The kernel linked
and final symbols, payloads and Multiboot load segments were checked.
The user subsequently reported successful fresh candidate replay and QEMU conformance: 57 ring-3 entries, 36 denials, zero unexpected faults and timeouts, and success-port shutdown. See the assurance registry; this is not independently attested. All this remains development evidence, not complete verification.

Build artifacts, reports and the manifest are saved under ignored
`build/target16-kernel-*/out/`. No generated executable or proof output
is committed to source control.
