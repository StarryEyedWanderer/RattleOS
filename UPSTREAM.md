# Upstream relationship and source boundary

- [Anthropic Rattle](https://github.com/anthropics/rattle) is the original language and proof-toolchain project.
- [Open Rattle](https://github.com/openrattleorg/rattle) is our community-fork upstream.
- [RattleOS](https://github.com/StarryEyedWanderer/RattleOS) is an independent x86-64 OS research project focusing on mandatory proof-gated execution.

## Retained in the active tree

The `rattle/`, `antt/`, `x86-model/` and `arm64-model/` trees, the root `docs/templates/` used by the language tooling, and their build files, standard libraries, examples, tests, models, license and notice texts are kept intact at the fork revision. The ARM model is retained for upstream consistency, not a claim of ARM OS support. The OS has its own `rattleos/` subtree; its [roadmap](rattleos/ROADMAP.md) is authoritative for this project.

The original [LICENSE](LICENSE), [NOTICE](NOTICE), [upstream modification inventory](FORK-CHANGES.md), and Git history remain available. The initial Open Rattle fork point is `4e520eef2f93859aea061e858b5d61e2b1b38e5c`; it is an unqualified candidate for toolchain migration, not a trusted release.

## Archived, not destroyed

The complete pre-cleanup tree is preserved in [archive/pre-os-cleanup-2026-12-20](https://github.com/StarryEyedWanderer/RattleOS/tree/archive/pre-os-cleanup-2026-12-20) at the immutable Git commit [`cbd7943285c3`](https://github.com/StarryEyedWanderer/RattleOS/commit/cbd7943285c3ff3d7109b1c7038c316fc2039a63).

| Archived material | Reason for removing from the active branch |
|---|---|
| [site/](https://github.com/StarryEyedWanderer/RattleOS/tree/cbd7943285c3ff3d7109b1c7038c316fc2039a63/site) | Upstream website and deployment assets, not OS code |
| [stack/](https://github.com/StarryEyedWanderer/RattleOS/tree/cbd7943285c3ff3d7109b1c7038c316fc2039a63/stack) | Web, cloud, UI and application libraries; Buzztail's separate command-side tooling is not the RattleOS package admission format |
| [rfcs/](https://github.com/StarryEyedWanderer/RattleOS/tree/cbd7943285c3ff3d7109b1c7038c316fc2039a63/rfcs), [reviews/](https://github.com/StarryEyedWanderer/RattleOS/tree/cbd7943285c3ff3d7109b1c7038c316fc2039a63/reviews), [skills/](https://github.com/StarryEyedWanderer/RattleOS/tree/cbd7943285c3ff3d7109b1c7038c316fc2039a63/skills) | Upstream research, reviews and contributor guidance; still available when useful |
| [Original README](https://github.com/StarryEyedWanderer/RattleOS/blob/cbd7943285c3ff3d7109b1c7038c316fc2039a63/README.open-rattle.md), [contributing](https://github.com/StarryEyedWanderer/RattleOS/blob/cbd7943285c3ff3d7109b1c7038c316fc2039a63/CONTRIBUTING.open-rattle.md), [security](https://github.com/StarryEyedWanderer/RattleOS/blob/cbd7943285c3ff3d7109b1c7038c316fc2039a63/SECURITY.open-rattle.md), [language roadmap](https://github.com/StarryEyedWanderer/RattleOS/blob/cbd7943285c3ff3d7109b1c7038c316fc2039a63/ROADMAP.md), governance and root YAML planning/checklist files | Separate upstream project administration from the OS |
| [Upstream GitHub automation](https://github.com/StarryEyedWanderer/RattleOS/tree/cbd7943285c3ff3d7109b1c7038c316fc2039a63/.github) and maintainer hooks/scripts | Remove unrelated deployment, automatic merge and issue bots; preserve OS-only static CI |

The upstream `rattle/bazel/buzztail.bzl` integration and compiler package tests remain in the language tree. Some upstream compiler documentation still refers to archived modules or processes; consult the reference snapshot for those links. No compiler, proof checker, machine model or historical OS artifact was changed by the cleanup.

To inspect the preserved tree without mixing it into the OS checkout:

```bash
git fetch origin archive/pre-os-cleanup-2026-12-20
git worktree add --detach ../RattleOS-upstream-reference cbd7943285c3ff3d7109b1c7038c316fc2039a63
```

Do not enable archived deploy or merge workflows or merge that reference branch wholesale into main.

## Sync and qualification policy

1. Review upstream commits and their dependency closures before importing.
2. Use a dedicated integration branch and keep the OS and upstream changes identifiable. Import the relevant compiler/model changes without reintroducing archived administration or application libraries by default.
3. Independently build the pinned candidate and replay relevant theorem checks and QEMU conformance, including negative cases. Keep the historical trusted lab and hashes unchanged.
4. Re-establish proof-to-machine-image binding and review trust assumptions before updating any trust pins.
5. If an archived module becomes an actual compiler or OS dependency, restore the minimal required subtree at a reviewed commit, including its licenses.

The only active GitHub Actions workflow is the RattleOS static repository check. No auto-merge or external deployment is configured in the active tree. Passing static checks does not qualify the compiler or prove the kernel.
