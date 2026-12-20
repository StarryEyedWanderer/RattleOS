# RattleOS milestone 13 — RFX-1 direct-object freestanding backend

**Status:** restricted development profile. Not an admission certificate, a portable ABI for all Rattle programs, or a verified kernel. The milestone 12 ring-3 gate and its strict-mode refusal remain untouched.

## Objective and boundary

Upstream's executable linker currently targets x86-64 Linux. RFX-1 provides a separate path for a deliberately small native-code subset, **without** extracting a function's machine-code bytes from an already linked Linux program. It reads the Rattle compiler's object file, selects an entry-point set, resolves its reachable function graph, applies relocations at new addresses, and emits a position-independent flat code image. A separately compiled verified Linux verdict is an independent reference for checking the object-to-image correspondence, not the source of the image's function bytes.

No source-to-machine-code proof for this new target or verified guest admission is asserted. The Linux verdict shares the Rattle compiler, so the reference comparison is not a completely independent compiler validation.

## Build pipeline

1. Replay the Rattle/AnTT theorem using the pinned compiler, checker, and available logic manifest. The fixture contains three total functions with eight explicit postconditions.
2. Generate the stock Linux verdict with checked theorem input, a 1 MiB stack/table reservation, and no fallback. Retain it and its hash as reference evidence.
3. Run the compiler's `bodies` and `object` steps from the same source. The object step alone is **not** a proof verdict.
4. Parse the pinned object format, check its version/header, block index, per-block checksums, bounded reads, and symbol identities. Select roots by fully qualified name and recursively resolve supported direct dependencies.
5. For each reachable function, relocate the independently generated object bytes to the corresponding addresses from the verdict ELF and compare the entire function against the verdict's symbol bytes. Refuse unresolved symbols, mismatching code, unsupported relocation kinds, and cyclic call graphs.
6. Lay out the selected functions and the explicit three-byte overflow trap with deterministic 16-byte alignment, fill signed relative displacements, and save `image.bin` plus the development-only `image.json` metadata. No ELF startup, dynamic loader, libc, Linux system call wrapper, allocator or other host runtime is copied.
7. Exercise the fixed fixture through a native harness and a separately bootable Multiboot harness. Preserve proof, source, reference ELF, object, and hashes in a fresh local build directory.

The output is 83 bytes for the current fixture: 45-byte composite, 13-byte minimum, 15-byte remaining-capacity function, alignment padding and the three-byte trap. Sizes are measured for the pinned compiler and options, not guaranteed for later versions.

## RFX-1 supported subset

- Compiler object magic: `rattle 178810e5606b0129 object\n`.
- x86-64 little endian; this initial fixture passes unsigned 64-bit scalars using RDI, RSI and RDX, returns a scalar in RAX, and expects an aligned writable stack. R15 carries the compiler's stack-floor guard. The harness supplies the floor and preserves the enclosing caller's R15.
- The linker accepts named code roots and acyclic reachable code functions, with direct signed 32-bit PC-relative calls/jumps. The special runtime overflow target is mapped to the known `int3; ud2` bytes, checked against the verdict.
- No layouts, static data access, TLS, heap allocation, jump tables, external libraries, portable syscall ABI, arbitrary runtime routines, recursion, or cross-object dependency support in this profile. Metadata for unused object records can be parsed and discarded; only reachable supported definitions are included.
- The flat image is relocatable as a whole because supported relocations are relative. The manifest records entry offsets, each function extent, the trap offset, counts and SHA-256 hashes; it explicitly says trusted admission is false.

The linker is not a general-purpose software validator. Relocation restrictions alone cannot rule out every unexpected instruction or prove stack bounds, nor does its JSON manifest authenticate an arbitrary claimed theorem. Only the embedded test program is rebuilt, proved and executed by the supplied script. The standalone linker compares its inputs but does not itself replay arbitrary proofs.

## Tests

- Positive theorem and native reference verdict execution.
- False implementation intentionally returns 1 for invalid input; AnTT must reject its cap and invalid-input obligation. It must produce no theorem.
- Complete relocated-code comparison against the verified reference for all three reachable functions.
- 15 negative parser/linker cases: header, truncation, trailing data, checksum, unknown/duplicate entry, unexpected/missing dependency, recursive graph, unsupported/overlapping/out-of-range relocation, altered object and reference bytes, missing verdict function.
- 102,197 boundary and pseudorandom vectors in the native harness (four calls per vector, 408,788 calls total); two independent copies of the linked bytes at different addresses.
- Independent boot harness: 3,197 vectors, 12,788 direct calls, including the composite at two page-aligned addresses. The final ELF contains two image sections that must each match the linker output exactly. The separate guest runs offline with no Linux or virtual disk. Success is the explicit QEMU debug-exit code, not just an absence of errors.
- Host validation performed during development: source theorem, incorrect-source rejection, object parse, exact correspondence, all 15 negative tests, all native test vectors, boot ELF assembly and embedded byte comparison. QEMU was unavailable in the authoring environment; the actual bare-metal execution is for the user's laptop.

## What milestone 14 must add

The remaining gap is formal rather than cosmetic: model the freestanding ABI, stack/resource accounting, permitted memory and instruction effects, the parser/linker and relocation semantics, failure/overflow behavior, and correspondence from source theorem to native code. Bind those proofs to exact emitted bytes, and have a verified admission decision consume that evidence. The branch to the overflow trap is not a formally specified fault-recovery path in RFX-1. The current development harness has no IDT for such recovery.

The milestone 12 admission kernel still denies new packages and has not been changed to run arbitrary RFX images. Do not make this new format an exception to the mandatory-proof requirement. Until there is a freestanding machine-level proof and a verified loader/boot chain, RFX-1 is a conformance artifact, not trusted-mode executable software.
