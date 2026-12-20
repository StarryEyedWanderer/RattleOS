# RattleOS Proof-Carrying Package (RPK-1)
Milestone 11 — version 1, development transport profile

## Purpose and limits

RPK-1 binds a program's exact executable bytes to the source, contract, proof,
theorem, model identity, logic, toolchain, target and dependency identities.
A digest identifies bytes; it is not a proof of correctness. An RPK is a
candidate for verification, not an authorization to execute.

The first profile is deliberately restricted to the RCS-1 resource-accounting
reference from milestone 10B. Its executable is a Linux x86-64 static PIE.
Its formal evidence consists of the separate resource-charge theorem and a
complete small abstract RCS-1 example. There is not yet an executable-level
refinement proof of the full RCS-1 model, nor a whole-program resource/effect
contract for the Linux runtime. The package has `development-only` admission.
It CANNOT authorize execution in RattleOS trusted mode.

## Byte format

All integer fields in the envelope are unsigned little-endian.

| Offset | Length | Meaning |
|---|---:|---|
| 0 | 8 | ASCII magic `RATTLEP1` |
| 8 | 4 | Manifest byte length M |
| 12 | M | Canonical ASCII-encoded JSON manifest |
| 12+M | variable | Section contents, concatenated in manifest order |

There is no compression, archive extraction, path supplied by the author,
padding, trailing bytes, or implicit section. The manifest is bounded at
16 KiB, each section at 2 MiB and the whole package at 8 MiB in this profile.
Every section must be nonempty. Files are read once into a bounded snapshot.

Canonical JSON is defined for this profile as Python-compatible JSON sorted
by key, separated by ',' and ':' with no whitespace, ASCII escaping, and no
NaN/Infinity. Only the exact version-1 schema and pinned profile metadata are
accepted. Duplicate keys, extra/omitted fields, wrong types, duplicate
section names, noncanonical encoding, unsupported profiles, out-of-bounds
sizes, inconsistent digests and undeclared trailing bytes are rejected.
A section descriptor is exactly `name`, `size` (integer byte count), and
`sha256` (64 lowercase hex characters). There are nine sections, in order:

| Section | Content |
|---|---|
| standard | RCS-1/0.1 normative standard text |
| source | Rattle source, including resource-charge ensures clauses |
| proof | AnTT proof of generated Rattle obligations |
| schema-project | AnTT project identity and prescribed library mount |
| schema | AnTT RCS-1 schema and complete abstract example |
| logic-args | Ordered logic library names and sandbox paths |
| logic-hashes | Pinned Rattle logic identity manifest |
| theorem | Rattle theorem artifact |
| executable | Exact compiled ELF64 bytes |

The package identifier is SHA-256 of the complete envelope, manifest and
sections. All section digests are checked independently. The ID changes
if any byte changes. There is no embedded self-referential package hash and
no signature requirement in this development profile.

## Metadata and trusted policy

The manifest records format, version, profile, development admission
classification, standard version, crate, entry point, architecture, ABI,
object format, semantic-model identity section, proof coverage, toolchain
identities, dependencies and runtime/compiler parameters. For this profile
the dependency array must be empty (no package-level dependencies; the
logic and compiler/runtime assumptions are separate). The compiler
optimization fuel setting is zero; it is not an execution-time budget.
The verdict uses stack and table-space reservations of 1 MiB each.
A full RCS resource/effect grant is not established for this executable.

An OS-supplied verifier policy fixes the approved contract standard, source,
proof, schema/project, logic identities and toolchain hashes. The package's
metadata has no authority to modify this policy or the target. The narrow
source/proof pinning intentionally admits only the 10B reference program:
future profiles must specify acceptable contracts separately from particular
implementations and supply proved dependency/semantic binding. A package
cannot assert its own trusted status or promote its own dependencies.

## Verification procedure

1. Decode once from a bounded, immutable byte snapshot and validate the
   complete canonical envelope and manifest.
2. Recompute section hashes; compare exact declarations with the local
   reference policy. Reject malformed ELF identification.
3. Verify the locally installed AnTT and Rattle toolchain hashes. Check the
   packaged RCS schema under the known AnTT project in a fresh isolated
   temporary workspace with a read-only logic checkout and no network.
4. Independently run the pinned Rattle theorem checker with the exact
   packaged source and AnTT proof and pinned logic arguments/hashes.
   Compare the freshly generated theorem byte-for-byte to the supplied
   theorem. Do not deserialize a supplied theorem as trusted input.
5. Compile a verdict independently using the freshly checked theorem
   and pinned parameters. Compare the entire freshly generated executable
   byte-for-byte to the packaged executable.
6. Report the package ID and reference replay result. Never execute the
   supplied ELF during these operations.

A changed program accompanied by freshly recomputed hashes is insufficient.
Even if attacker-controlled theorem or ELF bytes have valid section hashes,
they must equal the locally reconstructed outputs. Verification failure
rejects the package. Inspection alone checks only structure and profile;
it must be explicitly labeled not proof-replayed.

A full verifier run uses a new temporary directory. In the conformance suite
only, negative packages with identical replay inputs are compared to the
fresh result already produced in that same verifier process; no external
verification cache or package-supplied success flag is trusted.

## Conformance tests

- Positive: exact previous milestone source, formal evidence, theorem and ELF
  rechecked and reproduced from scratch.
- Negative: ordinary ELF, bad magic, truncation, trailing data, raw tampering,
  oversized manifest, missing/duplicate sections, invalid JSON sizes, duplicate
  keys, noncanonical JSON, seven tampered/rehashed pinned inputs, changed
  runtime/target/dependency/toolchain metadata, self-asserted trusted status,
  rehashed forged theorem, rehashed modified ELF and substitution of the
  unverified C/assembly test harness.
- Packaging never writes executable permission to package contents, never
  launches the payload, and publishes the resulting candidate only after
  all tests succeed.

## Remaining trust and milestone 12

The verifier/parser is Python running on the host, not verified Rattle kernel
code. It trusts the pinned toolchain, logic and native-extension assumptions,
Linux/Bubblewrap isolation, host integrity and hardware. Exact deterministic
output is a reference-profile requirement; differing tool versions or builds
are rejected. This is not a cryptographic attestation against arbitrary host
modification.

Milestone 12 must connect a fail-closed decision to execution mapping; checked
bytes must be the same immutable bytes actually loaded. It must distinguish
this development profile from future complete RCS-1 trusted profiles: no
claim that a Linux reference package meets whole-system trusted mode. Kernel
admission, general dependency graphs, granted resources, complete machine
semantics, compiler/loader proofs and the verified boot chain remain future
milestones. The 0.0.7a development VM is unchanged in milestone 11.
