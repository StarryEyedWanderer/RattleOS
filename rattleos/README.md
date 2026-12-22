# RattleOS

An independent, experimental x86-64 OS project using Rattle and AnTT. Our aim is mandatory functional, failure, effect and resource contracts for every admitted program, including the kernel itself. When evidence is missing, execution must be denied, not silently downgraded.

**Research prototype, QEMU only.** Our historical experiments contain trusted C/assembly boot and kernel glue, Linux-hosted tools and narrowly scoped verified leaves. The current strict kernel gate denies all development profiles. The complete OS is not verified, suitable for real hardware, or ready for untrusted packages. No agents or distributed governance are in scope.

## What works

- Linux-backed labs: verified demo, allocator, process reservations, persistent virtual filesystem.
- Independent Multiboot guest: physical-page bookkeeping, preemption, interrupts, ring-3 isolation and a deliberately limited Linux ABI (historical experiment).
- RCS-1 contract standard, RPK-1 development package format and a fail-closed executable admission gate.
- RFX-1 direct-object linking of a restricted freestanding image; RFX-P1 formal all-path proof of one exact 83-byte image with a 21-instruction, 16-extra-stack-byte bound. The selected x86 model, wrapper, boot glue and hardware correspondence retain explicit trust assumptions.

See [roadmap](ROADMAP.md), [contract standard](docs/rattleos-contract-standard.md), [package standard](docs/rattleos-package-format.md), [admission design](docs/rattleos-admission-design.md), [freestanding design](docs/rattleos-freestanding-backend-design.md), and [machine proof](docs/rattleos-machine-proof-design.md).

## Build the standalone kernel

The live kernel source is now organized by subsystem under [`kernel/`](kernel/), with Rattle and AnTT proof sources alongside the relevant code. It preserves the development-only admission-gated milestone 12 behavior. Milestones 13–14 are separate backend/model fixtures, not integrated into the kernel yet.

From the repository root, with the pinned historical toolchain and logic available:

```sh
make -C rattleos/kernel check
make -C rattleos/kernel run
```

See the [kernel build guide](kernel/README.md) for dependencies, trust limitations, fresh proof replay and QEMU operation. The original and extracted kernel built byte-identically using matching inputs; fresh proof replay and QEMU boot of the new build entry point remain to be tested on a compatible host.

## Reproduce the historical experiments

The original milestone scripts are preserved byte-for-byte in [milestones/](milestones/). Each writes source files and build artifacts into a **separate local lab**, not the Git checkout. They are deliberately coupled to historical toolchain and logic hashes; do not edit hash checks to make a different compiler pass. Use a dedicated Linux x86-64 development host or VM, Bash, GCC/binutils, Python 3, bwrap (unprivileged user namespaces), GNU coreutils, QEMU, static BusyBox and an appropriate bootable Linux image for early milestones. Rust with musl target is also needed for the comparative benchmark.

Defaults (override with environment variables as needed):
- `RATTLE_SANDBOX=$HOME/src/rattle-sandbox`: historical compiler/checker in `rattle-x86_64-unknown-linux-musl/`, experiments and outputs.
- `RATTLE_REPO=$HOME/src/rattle`: historical compatible source and generated `rattle/build/call-table/src`.
- `RATTLEOS_DIR=$HOME/src/rattleos-lab`: boot images, persistent virtual disk and package outputs.

This repository imports source and design artifacts only, **not** compiler archives, cached theorems, executable ELF images, disk images, raw host logs or the reference binary RPK. The historic toolchain is not assumed identical to this fork. Its pinned SHA-256 identities are:
- rattle: `f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0`
- antt: `d0c5009a2caf3a12c0257a93821281ee17e197efe77560d6b2658cbfbcccb6fe`

If you have the matching old tools and matching generated call table, [prepare-baseline.sh](tools/prepare-baseline.sh) is a new helper to generate the verified demo and initial logic manifests. It has not been tested end-to-end in the publishing environment. It refuses a different toolchain rather than weakening old proof requirements. Otherwise start with the independent Open Rattle compatibility effort below.

Run scripts with Bash rather than relying on executable mode. For the first Linux-backed milestones, `RATTLEOS_KERNEL` may need to point at a readable x86-64 Linux bzImage. Shut down the guest before proceeding to another milestone. Never attach real disks. Storage uses a dedicated 1 MiB virtual disk.

| Stage | Script | Purpose |
|---|---|---|
| 1–2 | tools/prepare-baseline.sh | Toolchain exercise and verified executable |
| 3 | milestones/rattle-allocator-benchmark.sh; milestones/rattleos-boot.sh | Benchmark and Linux/BusyBox lab |
| 4 | milestones/rattleos-supervisor.sh | Policy and Linux resource enforcement |
| 5 | milestones/rattleos-procman.sh | Live process manager |
| 6 | milestones/rattleos-storage.sh | Persistent storage |
| 7 | milestones/rattleos-freestanding.sh | No-Linux leaf harness |
| 8 | milestones/rattleos-kernel.sh | Independent kernel |
| 9 | milestones/rattleos-scheduler.sh | Preemptive scheduling |
| 10A | milestones/rattleos-abi.sh --build-only; milestones/rattleos-abi-fix.sh | Ring-3/Linux ABI and fix |
| 10B | milestones/rattleos-contracts.sh | RCS-1 |
| 11 | milestones/rattleos-packages.sh | RPK-1; regenerate reference package |
| 12 | milestones/rattleos-admission.sh | Mandatory development gate |
| 13 | milestones/rattleos-freestanding-backend.sh | Direct-object RFX-1 |
| 14 | milestones/rattleos-machine-proof.sh | Exact RFX-P1 proof and gate |

The historical reference package had SHA-256 `c75c191ed4f72429ad49e3bb9c39d5c4b81ea92db7c28b6cf0bd667661dae046`. This is an identity, not a trust certificate.

## 14.5: migrate to Open Rattle without loosening the gate

Use a separately checked-out candidate at community revision `4e520eef2f93859aea061e858b5d61e2b1b38e5c`. Review the fork changes before running its build tools. The upstream independent bootstrap (no supplied compiler) is documented in [rattle/README.md](../rattle/README.md); it may take several hours and requires substantial RAM. Do not overwrite the old tools.

From your local clone of this repository (if needed, clone it first with `git clone https://github.com/StarryEyedWanderer/RattleOS.git ~/src/RattleOS`). Restore the user-local Rust toolchain path in new terminals:

```bash
export PATH="$HOME/.cargo/bin:$PATH"
cd "$HOME/src/RattleOS"
git clone --no-checkout https://github.com/openrattleorg/rattle.git "$HOME/src/open-rattle-candidate"
git -C "$HOME/src/open-rattle-candidate" checkout --detach 4e520eef2f93859aea061e858b5d61e2b1b38e5c
(cd "$HOME/src/open-rattle-candidate/antt" && rustup target add x86_64-unknown-linux-musl)
(cd "$HOME/src/open-rattle-candidate/rattle" && JOBS=3 CARGO_BUILD_JOBS=4 ./bootstrap.sh)
bash rattleos/tools/migration-check.sh "$HOME/src/open-rattle-candidate"
```

The candidate probe uses the host process's available CPUs by default. Use `RATTLE_THREADS=12 bash rattleos/tools/migration-check.sh "$HOME/src/open-rattle-candidate"` to restrict proof workers if needed; the kernel candidate and loader builds use the same setting and record it. Historical milestone scripts retain their original thread settings.

The candidate probe extracts exact fixtures from our historical scripts, checks the contract schema and two negative cases, builds fresh source theorems/verdicts, tests proof rejection, uses the original RFX linker with a candidate-only adapter pinned to the observed `b742238308a7295c` object header, demands the exact RFX-P1 image hash, checks the 50 pinned dependencies, and repeats the formal machine-model checks and eight negative cases in isolated bwrap commands. It writes only to a fresh temporary directory. It does not execute any candidate-produced ELF or replace the pinned historical identities. If format/bytes/model/dependency identities differ, it stops for review. A pass of these probes alone is only limited compatibility evidence; the separate candidate kernel build performs broader replays and boot tests. On 2026-12-20, the user reported that all four restricted compatibility stages passed, including exact-image and machine-proof replay with all negative controls. The candidate-only adapter preserved the original parser, relocation, correspondence and exact-image checks. See [assurance evidence](docs/ASSURANCE.md#open-rattle-candidate-compatibility) for the scope. On 2026-12-20 the user also reported a successful candidate kernel build, guest admission tests and success-port shutdown. Trust/configuration review and independent reproduction are still pending; do not substitute candidate binaries into the existing pinned historical build. Use the separate `make -C rattleos/kernel candidate-run` development profile to rerun the restricted checks, re-prove the real kernel leaves and rebuild/replay a candidate-only RPK before offline QEMU boot. See [candidate build instructions](kernel/README.md#open-rattle-candidate-kernel-separate-development-profile).

## Static repository integrity check

Run `make -C rattleos/kernel check` from the repository root. This verifies historical source identities, shell/Python syntax, the fixed 83-byte model image, and reconstruction of the original monolithic kernel from the new modular sources, not mathematical proof soundness. See [ASSURANCE.md](docs/ASSURANCE.md).

## Upstream

This repository is a fork of [Open Rattle](https://github.com/openrattleorg/rattle), in turn forked from [Anthropic Rattle](https://github.com/anthropics/rattle). Keep upstream history, notices and license intact. Use the separate `rattleos/` directory for OS work and upstream isolated changes for contributions to compiler/backend development. RattleOS experiments were developed with AI assistance and user-run QEMU testing.

## Milestones 15–21: standalone candidate development kernel

Use the pinned candidate, already independently built, and run `make -C rattleos/kernel loader15-run`, `target16-run`, `memory17-run`, `irq18-run`, `trust19-run`, `storage20-run`, `device21-run`, or `sys22-run`. The user reported successful QEMU conformance through milestone 20 and milestone 21 live device tests, including reboot persistence and repeated ATA tests. Milestone 22 adds a restricted syscall ABI, four total Rattle policies, and an exact abstract machine path for a two-call shim; historical proof and native/link checks passed but fresh candidate replay and live guest tests remain pending. See the [kernel build guide](kernel/README.md), [memory contract](kernel/memory17/README.md), [interrupt and scheduling contract](kernel/sched18/README.md), [kernel trust foundation](kernel/trust19/README.md), [storage contract](kernel/storage20/README.md), [device capability contract](kernel/device21/README.md), and [SYS22 syscall contract](kernel/sys22/README.md). The strict gate still denies all current packages.
