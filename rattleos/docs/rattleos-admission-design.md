# RattleOS milestone 12 — mandatory admission gate (development lab)

## Goal

Remove the old unchecked ELF execution path. The kernel must deny a user
execution request before creating any executable user mapping unless the
local gate approves the exact input. The reference development profile is
not a claim of RCS-1 trusted mode, which remains unavailable.

## Fixed approved reference

Before building the new boot image, the host independently replays the
milestone 11 package's proof and reproduces its theorem and full Linux ELF,
using the pinned RPK verifier and toolchain. The builder then accepts only
this RPK identity:

    c75c191ed4f72429ad49e3bb9c39d5c4b81ea92db7c28b6cf0bd667661dae046

The full package is included in kernel supervisor-only memory. Its two
audited position-independent Rattle leaf functions, charge_status and
charge_after, are the only permissible user code in this profile. They are
copied directly from the exact package at fixed, audited offsets, not from
a separate unchecked executable. Linux startup/runtime and generic ELF
mapping are not supported in this image.

The kernel computes SHA-256 of a bounded candidate snapshot before any
executable mapping. The supplied package cannot choose a proof flag,
identity, entry address, offset, target, grant, or admission profile.
An actual new package requires a new proof and trusted profile;
self-consistent hashes alone cannot authorize it.

## Admission theorem

The Rattle function admit(mode,identity,grant) returns 1 precisely when
mode = 1, identity = 1 and grant >= 2, and otherwise returns 0.
All arguments are u32; the theorem proves result range, strict-mode
denial, sufficiency and necessity for approval and totality. Mode 1 is the
explicit reference development mode; mode 0 is strict. Identity is computed
by the kernel from the exact package digest, not supplied by the request.
Grant is the minimum of the requested quota and available physical frames.
The gate consumes two user frames per invocation (one code, one stack).
These are not complete RCS-1 system resource contracts.

The checked Rattle verdict is compiled with fuel=0 and fixed stack/table
reservations. Only the exact audited 30-byte register-only admission leaf
is extracted; the builder checks those bytes again in the final kernel.
The C hash adapter, boot, and kernel are still part of the trusted test
harness, not themselves mechanically verified.

## Mapping and execution

Single vCPU, interrupts disabled from identity check through copy/seal.
Only after the gate decision succeeds does the kernel allocate two
pages, initially user-writable and NX. The selected leaf's bytes are
copied directly from the admitted snapshot and compared again. The code
PTE is switched to user read/execute (not writable); the stack remains
writable/NX. The kernel enters ring 3 at the fixed leaf entry, with only
the three arguments in registers. No Linux runtime or user trampoline is
injected. Kernel mappings remain supervisor-only, including the direct
physical aliases. The code page's unused zero padding is not a separately
certified instruction entry point.

The function returns by RET to an unmapped sentinel, recognized only when
the user-mode instruction-fetch fault, RIP, CR2 and resulting stack pointer
all match the expected return. The kernel captures the full 64-bit RAX
value, switches back to kernel CR3, restores segment state, releases/scrubs
the frames and verifies accounting. All syscalls and other unexpected
faults terminate the invocation; PIT budget limits it to 100 timer ticks.
The timer limit is a runtime mechanism under the VM's clock assumptions,
not a formally proved real-time bound.

## Tests

Host: three standard SHA-256 known-answer vectors; package identity and
tampered/rehashed package rejection; 262,360 Rattle decision tests
(64^3 plus six boundary values cubed); native tests of exact packaged
resource leaves; final linked symbol, embedded package and loaded segments
checked against their inputs.

Guest: boot performs five real gate denial requests (strict, raw ELF,
truncation, rehashed mutation, insufficient quota), verifies that neither
admitted entry count, executable mapping count nor used frames changed,
then calls the exact two Rattle leaves on seven pairs of boundary cases
(14 calls). Mapping permission, completion, kernel return and reclamation
checks run on each call. These guest tests must be observed in QEMU;
the assistant's workspace lacks QEMU, so live guest behavior is not yet
confirmed there.

Shell:
- packages — show the pinned package ID and profile.
- run charge LIMIT USED UNITS — execute the two leaves; report status and after.
- run hello / forged / truncated / lowgrant — real negative gate requests.
- gatetest — repeat tests.
- userstats — mode, denied requests, executable mappings, entries, faults, timeouts.
- strict — irreversible lock for the current boot; all user execution denied.
- poweroff — exit the offline VM.

## Remaining trust and scope

This is an independent development image, not a general-purpose package
loader, verified boot, or verified kernel. The runtime uses an exact
build-time proof-replayed allowlist, not an on-guest AnTT checker. It only
loads known leaf slices and has no external package input/filesystem yet.
SHA-256 implementation, C/assembly loader, kernel scheduler and allocator
adapters, machine semantics and root of trust still require proofs and
refinement. The current development kernel and its built-in test code are
not held out as fully RCS-1 verified. Strict mode is a denial lock, not a
certified OS state. There is no unproved generic userspace execution option
in this image. Keep it offline in QEMU; prior images remain untouched.
