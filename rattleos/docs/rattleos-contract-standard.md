# RattleOS Contract Standard 1 (RCS-1)
Version 0.1 — Milestone 10B, normative target

## 1. Scope and constitutional rule

Every executable component MUST have a machine-checkable contract and a proof
of compliance before it may execute in RCS-1 trusted mode. This includes the
kernel, boot code, system services, drivers, libraries, plug-ins, applications,
and generated machine code. Dependencies are subject to the same rule. Being
privileged, signed, installed by root, or part of a recovery image is not an
exemption. Unproved execution, including ordinary Linux-compatible binaries,
MUST NOT be available as a fallback in trusted mode.

An explicitly identified, minimal root of trust is unavoidable: hardware and
its assumptions, the initial proof-checking/boot mechanism, and the logical
foundation used to interpret proofs. Its size and assumptions MUST be published,
and its software implementation MUST itself be a verification target. No
unrestricted kernel or language runtime may be hidden in this root.

The current 0.0.7a kernel is a development environment, NOT an RCS-1 trusted
system. This standard establishes requirements, not a claim of present
whole-system verification.

## 2. Contract

A component MUST specify each externally invocable operation as a typed
transition over an explicitly defined state, input, result, and effect trace.
A service or kernel may run indefinitely, but each admitted bounded operation
or scheduling quantum MUST satisfy its own progress and resource contract.
In particular, a finite operation may not silently hang forever.

The contract contains:
- **Invariant:** legal initial and subsequent modeled states, including ownership.
- **Precondition:** valid inputs, required authority, and environmental assumptions.
- **Success:** a predicate connecting the initial state, input, final state, and result.
- **Declared failure:** the exact set of permissible failure categories.
- **Failure:** a predicate connecting the initial state, input, final state, and failure category. Specify what may already have changed, rollback or recovery duties, and permitted externally observable consequences.
- **Budget:** a maximum for each required resource, including transient use.
- **Effects:** permitted observable interactions with memory, devices, files,
  other components, and the outside world. Authority comes from OS-defined
  capabilities, not from the component's own assertion.

A successful outcome MUST establish the precondition and success predicate. An
invalid input in a valid starting state MUST return INVALID_REQUEST, with the
declared failure behavior. The precondition may not be used to avoid checking
arbitrary input at the entry boundary. Failure MUST be explicit and preserve
required invariants; an uncontrolled crash, trap, or infinite loop is not a
failure result. When integrity is already lost, fail-stop under a separately
specified recovery contract rather than pretending to restore an invariant.

The OS selects acceptable specifications. A tautological or irrelevant success
predicate does not establish useful functionality merely because it is provable.

## 3. Canonical outcomes

Success and failure are distinct tagged outcomes in the formal schema. The
following numeric values are the preliminary status-code encoding for leaf
interfaces, not a general application exit status ABI.

| Value | Meaning |
|---:|---|
| 0 | SUCCESS |
| 1 | INVALID_REQUEST |
| 2 | DENIED |
| 3 | RESOURCE_LIMIT |
| 4 | EXTERNAL_IO |
| 5 | DEPENDENCY_FAILED |
| 6 | CANCELLED |
| 7 | INTEGRITY_ERROR |
| 8 | DEADLINE |

A program declares only failures that its implementation and model allow.
Asynchronous faults, clock expiry, and cancellation need explicit semantics,
including how the OS stops a component and safely releases its reservations.
Failure handlers and recovery operations are executable components too.

## 4. Resource accounting

Every field is a nonnegative integer. A zero budget means zero permission, not
unlimited. The actual use MUST be within the declared budget at every modeled
prefix, and that budget MUST be within the OS grant.

| Field | Unit and meaning |
|---|---|
| fuel | Cumulative model-defined abstract steps; not a promise of wall time |
| peak_pages | High-water mark of resident/reserved 4 KiB pages, including accounted mappings |
| stack_bytes | High-water mark of stack bytes |
| durable_bytes | High-water mark of charged persistent storage occupancy/reservations |
| io_bytes | Cumulative transferred bytes |
| messages | Cumulative delivered/attempted messages as defined in the pinned model |
| elapsed_ticks | Cumulative elapsed ticks of the named model clock |

The model defines precisely what each counter charges, its starting baseline,
ownership, sharing, and transfer rules. Charge or reserve before use; no
overflow, wraparound, double allocation, or double counting of released
resources. Refund and replenishment require explicitly authorized transitions.
Budgets for concurrent operations compose within the parent grant. Fuel and
elapsed time are independent: a real-minute guarantee requires a justified
hardware, scheduler, and clock model.

The resource reference leaf in 10B covers a positive cumulative charge on a
single 64-bit ledger. It checks remaining capacity before addition, denies
over-limit and zero requests without modifying the ledger, and flags an
already-invalid ledger for fail-stop. A concurrent caller will need synchronization
and a proof of atomic commit; two separate leaf calls are not a transaction.

## 5. Required proof obligations

The formal AnTT interface is parameterized by a Contract and the OS-supplied
Model. It requires an Evidence record with all six fields:

1. budget_within_grant — declared resources fit the authoritative grant.
2. terminal_exists — there is a terminal modeled execution from every valid
   starting state and every input.
3. no_bad — no modeled divergent, stuck, unauthorized, or uncontrolled-fault
   execution path is possible from those states.
4. terminal_sound — every modeled terminal execution satisfies its outcome,
   final invariant, resource budget, effect predicate, and OS authority.
5. invalid_input — failure to meet the precondition implies INVALID_REQUEST,
   not successful execution.
6. prefix_sound — every modeled observable execution prefix preserves the
   invariant, resource limits, permitted effects, and OS authority.

The Model MUST be chosen, versioned, and pinned by the OS, covering every
reachable executable path, including interrupts, concurrency and external
inputs as applicable. A component may not invent a model that omits unwanted
paths. Terminal existence alone is not a universal termination proof.
A logical proof about an abstract model is not a proof about machine code
until a refinement/correspondence theorem establishes that connection.

## 6. Proof-carrying executable requirement

A future RCS package MUST bind the precise executable bytes, contract,
reference semantics/model, target architecture and ABI, dependency identities,
proof evidence, and relevant toolchain/logic identities. The admission checker
MUST verify the binding, evaluate the proof under the approved root of trust,
and validate grants and policy before mapping any pages executable. Dependencies
must be admitted as well. Hashes establish identity, not correctness; signatures
establish provenance, not correctness. Missing, stale, incomplete, or invalid
proofs and modified executables MUST be rejected. Any writable-to-executable
transition also requires admission.

No holes, admitted axioms outside the approved logical foundation, unchecked
native/foreign proof extensions, or bypass flag are allowed. Compiler correctness
or independently validated machine-code correspondence is required. Hardware
behavior, model limitations and any remaining native trust assumptions MUST
be recorded explicitly. Testing is complementary evidence, never a substitute.

## 7. 10B conformance deliverable and limits

10B provides the formal schema (Contract, Model, Evidence), a fully populated
small abstract Boolean-operation example and negative proof fixtures, plus a
separate, formally checked Rattle resource-accounting reference. The reference
is checked using the pinned Rattle compiler and logic set, and exact leaf
machine-code bytes are tested against an independent full-width arithmetic
oracle. These are separate proofs/tests: the executable is not yet an
instantiation of the full RCS-1 Evidence interface over actual OS instructions.
The Rattle verdict is a Linux-target verdict under the toolchain's assumptions,
with a 1 MiB stack and 1 MiB table-space reservation. The existing kernel,
hardware, boot chain and C/assembly test harness remain unverified.

Passing the 10B conformance suite demonstrates the standard and its reference
artifacts. It does not grant trusted status to the current OS.

Next:
- 11: proof-carrying executable package format, binding all required artifacts.
- 12: fail-closed admission gate; remove the unchecked execution path from
  the trusted-mode design.
- Subsequent milestones: machine semantics, freestanding compiler/runtime,
  verified boot, kernel subsystems, drivers and userspace, and whole-system
  composition. Only declare trusted mode complete when its root and all
  reachable executable paths satisfy these obligations.
