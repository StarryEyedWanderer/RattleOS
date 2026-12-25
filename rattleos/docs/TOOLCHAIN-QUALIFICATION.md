# Open Rattle toolchain qualification

The normal RattleOS 0.0.16 build continues to use the independently bootstrapped
Open Rattle revision `4e520eef2f93859aea061e858b5d61e2b1b38e5c` and its
previous toolchain, machine-image and proof-dependency pins.

The user reported successful milestone-22 QEMU boot, repeat live syscall tests,
persistent record 3, zero outstanding grants/loader roles and clean shutdown.
The expected deliberate timer timeout was present; there were no unexpected
user faults. This is the last known-good baseline for the restructuring.

## Selected upstream revision

- Previous: [4e520eef2](https://github.com/openrattleorg/rattle/commit/4e520eef2f93859aea061e858b5d61e2b1b38e5c)
- Initial candidate: [f463f468](https://github.com/openrattleorg/rattle/commit/f463f468d57094d497aeca632e2f3d28089918ef), rejected at Stage 1 because the checked-in parser reference types lacked `BeforeBound`.
- Intermediate candidate: [ee747957](https://github.com/openrattleorg/rattle/commit/ee747957dc45cf5ed9d8c9a964992a070a7ed62d), the upstream fix for that exact failure (December 22).
- Selected candidate: [f9cd6f89](https://github.com/openrattleorg/rattle/commit/f9cd6f89d1423695806cc7320c71807d98fb471c), upstream main as of December 25, 2026. It includes the bootstrap fix.
- [Comparison](https://github.com/openrattleorg/rattle/compare/4e520eef2f93859aea061e858b5d61e2b1b38e5c...f9cd6f89d1423695806cc7320c71807d98fb471c): 4,057 commits ahead, 0 behind. The selected candidate is 2,401 commits beyond the fix.
- RattleOS baseline: [cb9d3eea](https://github.com/StarryEyedWanderer/RattleOS/commit/cb9d3eea4ca6169670a6cf8fbf6b0b4f0e3bbd3a).

The initial targeted source comparison through f463f468 found changes in compiler lowering, borrow
checking, optimization, code generation, object and link implementation,
prover, CLI, and AnTT's fast judge implementation. Windows host/target support
is being developed, with judge memory-reservation changes and a separate Windows
bootstrap. The x86 model Git tree, Rattle logic Git tree, AnTT library Git tree,
Linux library-declaration BUILD file, mount generator and Rust nightly pin
were unchanged at the initial candidate. The December 25 revision changes the
x86 model, Rattle logic and AnTT library trees relative to the intermediate fix;
its Rust nightly, 42 logic-library declarations, source hash generator format,
and Linux bootstrap artifact locations still match the targeted inspection.
The `BeforeBound` reference entry is present. The checked AnTT source trees contain vendored links: actual
resolved dependency bytes must still pass the existing checks. This is a
targeted comparison, not a complete audit of the initial or selected revisions; the compare
API's per-file list is capped, and the upstream compiler and checker remain
part of the trust base.

The inspected Linux bootstrap still requires the pinned Rust nightly, the
x86-64 musl Rust target, a C compiler and network access for Cargo. The candidate
is selected by an immutable SHA rather than moving main.

## Step 1 — Independent bootstrap

On the Linux host (do not run inside RattleOS). If the initial candidate checkout already exists, update it to the selected revision while retaining its Cargo cache. Do not discard local changes:

```bash
cd ~/src/open-rattle-qualification-f463f468
git status --short
# Proceed only if the status is clean.
git fetch --no-tags origin f9cd6f89d1423695806cc7320c71807d98fb471c
git checkout --detach f9cd6f89d1423695806cc7320c71807d98fb471c
bash rattle/reference/mounts/generate.sh --check
```

Then run (fresh users can skip the existing-checkout commands):

```bash
cd ~/src/RattleOS
git pull --ff-only
export PATH="$HOME/.cargo/bin:$PATH"
systemd-inhibit --what=sleep --why="Qualifying Open Rattle" \
    python3 -E -B rattleos/tools/qualify-toolchain.py bootstrap
```

This creates or reuses `~/src/open-rattle-qualification-f463f468` (the directory
name is retained for cache reuse) and checks out only the pinned candidate.
The reference-mount consistency check runs before compiling AnTT. It does not modify the currently qualified
`~/src/open-rattle-candidate`, the main RattleOS build or the guest disk. An
existing candidate checkout is accepted only at the exact revision and origin,
with no tracked changes or nonignored untracked files. Bootstrap starts from
AnTT, not the previous compiler. It runs upstream's build as the local user
(no sudo). It checks the final compiler against both stage 4 and stage 5 and
records Rattle, AnTT and generated compiler-source identities.

Upstream documents a four-to-six-hour source bootstrap on 12 cores and 32 GiB
RAM. On the user's 22 GiB machine, the existing swap helps avoid memory
exhaustion but can increase build time. Stage 1 automatically chooses jobs based
on available memory; the runner defaults Cargo to four jobs unless the host
sets CARGO_BUILD_JOBS. Subsequent compiler stages use upstream's own parallelism.
The proof-worker setting is not capped. Bootstrap logs are placed in a unique
`~/src/open-rattle-bootstrap-*/bootstrap.log`.

## Step 2 — Rehearse complete compatibility

```bash
python3 -E -B rattleos/tools/qualify-toolchain.py rehearse
```

The runner extracts **only** the tracked RattleOS source subtree at the baseline
commit into a fresh `rattleos/kernel/build/toolchain-rehearsal-*/` workspace.
It specializes exactly four files **in that copy** for the observed toolchain
hashes, pinned revision, explicitly separate rehearsal package profile, and
compiler-source-derived object format identity. The precise diff is recorded
as `identity-only.patch`, and the upstream path-change list is retained.
These observed identities are **not independently approved pins**.

The existing isolated candidate pipeline then performs the complete 0.0.16
proof replay, direct-object correspondence and exact-code checks, original and
alternate machine models, 26 negative package checks, 24 negative kernel
proofs, the included model/schema negative controls, native regression tests
and final linked-image audits. No preexisting proof logs are accepted as fresh
evidence. Historical image, logic-dependency, proof and policy pins are never
changed. The original parser is still used and must accept only the exact
expected object header, now derived from the bootstrap's generated source hash;
the exact 83-byte image, all audited kernel leaves, layout and syscall fixture
checks must hold. The candidate verdict executables are not run. Native tests
only use the audited existing machine-code slices; the proof tools run in the
existing bwrap isolation. The rehearsal builds an isolated development image
only, with strict-mode authorization still false. It does not start QEMU.

If a proof, dependency, parser, native test or expected machine byte differs,
the rehearsal stops; the log is diagnostic evidence to review. Do not change
expected hashes to force progress. In particular, matching new bytes alone
would not establish correctness.

On completion or failure the runner writes `qualification.json`, `replay.log`
and the temporary build's existing evidence reports. Share the printed summary
and any error excerpt. The old default toolchain is intact.

## Step 3 — Review, pin and test

Only after reviewing the new source/observed binary identities and a successful
complete rehearsal should a separate update record the new toolchain profile
in the maintained build. Run the candidate's live QEMU boot and explicit
conformance tests, compare resource accounting, persistence, syscall results
and shutdown against the successful 0.0.16 baseline, and keep rollback to the
previous toolchain available. The new default is not selected until this step
succeeds. Independent checker/backend trust review remains a distinct
assurance task; a self-hosting fixed point and successful replay are not a
theorem of compiler correctness.

The boot redesign, repository cleanup and general package/strict-mode work
are deliberately deferred until qualification of this revision.
