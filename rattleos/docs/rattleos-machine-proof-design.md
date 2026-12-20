# RattleOS milestone 14 — RFX-P1 fixed-image machine proof

**Status:** exact-image proof using a restricted sequential x86-64 model; development lab. This is a substantive machine-path proof, not a proof of arbitrary x86 binaries, the general Rattle compiler, the entire kernel, or the boot chain. The milestone 12 strict gate stays locked. No new package is admitted in trusted mode.

## 1. The artifact being proved

The input is the intact milestone 13 RFX-1 image, not a newly hand-written machine-code substitute. Its size is 83 bytes; its SHA-256 is:

`7fa86b189c684ed1099cbc4e32f0d184d12589194c7892748fa02fed11e9bc6d`

The script locates a completed milestone 13 build, checks its evidence manifest, compares its source and proof-source hashes against the known fixture, and copies the image. It generates the exact byte list in the AnTT model directly from the artifact and refuses any different hash or length. The AnTT theorem checks the object of interest (the byte list) rather than a hash proposition supplied by an executable author.

Three entry offsets: bounded 0, lower 48, remaining 64. The separate overflow trap begins at 80. The exact known encoding table is limited to this fixture; the decoder matches each supported byte prefix, not a manually chosen instruction at a given PC. Twenty-seven decode equalities are checked, including each reachable instruction start and the fallback UD2 encoding. Model execution fetches from the byte list at its actual relative PC. Calls and conditional branches apply the corresponding encoded displacement; unsupported decodes are stuck and rejected by the normal-execution proof. The byte list also has a proved length of 83.

## 2. Model, inputs and semantics

The AnTT state includes relative PC, the scalar argument/result/temporary registers, the comparison operands, granted stack depth, a typed stack, peak extra stack bytes, instruction count, stack reads and stack writes. The stack contains vacant, initialized data, relative return-address or original caller-return cells. Calls push a return address; RET consumes the corresponding cell. A malformed typed stack access is modeled as invalid. Arithmetic uses native natural numbers; the explicit valid-subtraction and range lemmas connect the relevant unsigned arithmetic to the 64-bit range. In particular, the subtraction instruction is reached only on the unsigned comparison's valid branch. The abstract comparison pair captures exactly the flags tested by the selected branches; unrelated flags are not modeled.

Assumptions when interpreting this restricted model as x86-64 execution:

- x86-64 long mode, ordinary scalar instruction semantics, correct entry address and ABI; arguments are unsigned 64-bit values.
- Low-half canonical, aligned stack with a valid caller return cell and writable, non-aliasing memory below the entry RSP. R15 represents the stack floor. The signed guard branch is reduced to the grant comparison by an arithmetic lemma under these address assumptions.
- Immutable image for the duration of execution, no asynchronous interruption, no concurrent modifications, no faults due to unmapped pages or hardware, no DMA interference, and valid page/segment setup. The model excludes instruction fetches from the data-access accounting.
- A relative address is interpreted at its selected placement; caller-return is represented by a sentinel. Memory outside the typed stack and unobserved registers/flags are not modeled. The correspondence between this restricted instruction model and a full ISA/hardware model is still trusted, not formally derived from upstream's complete x86 semantics.

The small AnTT decoder and evaluator themselves are executable definitions. The evaluator expands a finite decision tree over the actual symbolic comparison operands and proves both mutually exclusive outcomes, including unreachable branches by contradiction. A separate theorem using native decidable arithmetic selects exactly the branch whose inequality holds and transfers the all-path proof to deterministic execution. Unknown decode, modeled invalid accesses, fuel exhaustion, and unexpected traps are rejected in the success domain.

## 3. Formally checked results

For all natural inputs (in particular, every unsigned 64-bit input):

- lower = min(a,b)
- remaining = max(limit - used, 0)
- bounded = min(max(limit - used, 0), request)

The exact composite result implies the three original source postconditions (limit/request cap, remaining-capacity cap under valid input, and zero under invalid input). This is extensional agreement with the intended source behavior, not a general theorem that the compiler preserves all source semantics.

| Entry | Maximum modeled instructions | Extra stack bytes | Maximum stack reads | Maximum stack writes |
|---|---:|---:|---:|---:|
| lower | 4 | 0 | 1 | 0 |
| remaining | 5 | 0 | 1 | 0 |
| bounded | 21 | 16 | 4 | 3 |

The counts exclude the caller, initial CALL, instruction fetches, admission wrapper, interrupt handling, and boot harness. They are not CPU cycle or wall-time bounds. All successful paths return to the modeled caller, consume the caller-return cell, and have no residual callee stack. The independent monotonicity theorem establishes that every modeled transition preserves/increases peak and cumulative counts. A chain theorem and prefix theorem derive the same bounds for any earlier state that reaches a bounded terminal state. All modeled data accesses are the modeled stack operations; neither I/O nor heap/durable/network operations exist in this restricted instruction set.

The composite requires at least 16 extra stack bytes. A grant of 0–7 in the modeled unadmitted guard test reaches the INT3 at byte offset 80 at instruction count 4, before any modeled stack read/write. An RSP adjustment itself may already have occurred; that is not a data access. A grant of 8–15 is insufficient even though the compiler's initial guard may clear: the admission preflight must deny it before execution. The test harness therefore does not execute low-grant requests. Actual exception delivery and recovery at INT3 are not verified or exercised in this harness.

## 4. Evidence and admission

AnTT independently rechecks the actual model with cache disabled, 94 admitted declarations, 48 reached dependency modules checked (50 pinned module/project-file hashes), zero assumed axioms and zero holes. The report discloses the trusted native `nat` arithmetic extension; this is not an axiom-free/no-trusted-code hardware claim. The pinned AnTT executable, library sources, checker report, model, and exact image are retained and hashed.

The formal `Qualified` predicate requires exact identity evidence, stack >=16, fuel >=21, reads >=4, and writes >=3. A decidable admission proposition and `qualified_exec` connect that grant to the all-path success theorem; proofs reject insufficient stack/fuel grants. The separate development-only assembly wrapper implements the fixture policy using pointer selection limited to known images, a byte-by-byte comparison before indirect entry, comparisons of the resource grants, and an R15 floor fixed to 16 extra bytes. The wrapper is tested, not formally machine-proved. Only the two preembedded copies can execute. A third deliberately altered data copy is denied and never executed. The wrapper consumes externally established proof evidence, not an arbitrary executable's self-assertion. The boot ELF itself is checked against the proved image sections and locally hashed; it is not signed, secure-boot-attested, or immutable against the host.

## 5. Tests

- Eight fresh negative AnTT projects: altered relative call displacement, truncated image, altered opcode, false 15-byte stack limit, false 20-instruction limit, false three-read limit, false two-write limit, and wrong result. Each must fail for the expected decode or proof reason; missing dependencies, parse errors, or unrelated failures do not count.
- 102,197 native test vectors, each on two placements: 204,394 successful gated calls; ten rejected insufficient grant or identity cases. Native assembly shares the same gate implementation as the boot harness. Native Linux is only a host execution environment for these tests.
- QEMU Multiboot harness: 3,197 boundary/pseudorandom vectors at each of two placements (6,394 gated calls), ten negative gate tests, success-port exit. No Linux, disks, or network in the guest.
- Development validation: end-to-end host build and proof checks, all eight rejected proofs, native calls/denials, ELF assembly and both embedded image byte comparisons. QEMU unavailable in the authoring environment; the actual bare-metal run is to be verified on the user's laptop.

## 6. Remaining verification boundary / milestone 15

This proves functional behavior and bounded resource use for one exact native image in a deliberately small instruction model. It does not prove arbitrary package contents, the RFX linker/parser for general inputs, complete RCS-1 contracts or physical effects, the x86 exception mechanism, the assembly admission wrapper, privileged boot code, memory mapping/ownership, or hardware refinement. The currently trusted model and checker/native arithmetic must be made part of an explicit boot trust chain. A future verified loader must consume authenticated proof evidence, bind it to immutable executable mappings and enforce grants; no strict-mode exception should be introduced to gain execution convenience.

Next: verified loader and boot-chain design with a minimal, explicitly enumerated trusted computing base, proof of executable mapping integrity, and proof of admission enforcement. Continue toward replacing the C/assembly/kernel development harnesses rather than treating them as verified merely because they call a proved program.
