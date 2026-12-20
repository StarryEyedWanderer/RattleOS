# Upstream relationship

- [Anthropic Rattle](https://github.com/anthropics/rattle) is the original language and proof-toolchain project.
- [Open Rattle](https://github.com/openrattleorg/rattle) is our community-fork upstream.
- [RattleOS](https://github.com/StarryEyedWanderer/RattleOS) is an independent OS research project focusing on proof-gated execution.

## Preserved upstream material

The original Open Rattle readme, contribution and security policies are retained as [README.open-rattle.md](README.open-rattle.md), [CONTRIBUTING.open-rattle.md](CONTRIBUTING.open-rattle.md) and [SECURITY.open-rattle.md](SECURITY.open-rattle.md). The inherited root `ROADMAP.md` is the language project's roadmap; the [RattleOS roadmap](rattleos/ROADMAP.md) is separate.

The original [LICENSE](LICENSE), [NOTICE](NOTICE), language sources, formal models, logic, toolchain, Git history and [fork changes inventory](FORK-CHANGES.md) are preserved. RattleOS modifications to upstream documentation and GitHub templates are organization changes, not compiler changes.

The initial RattleOS fork point was Open Rattle commit `4e520eef2f93859aea061e858b5d61e2b1b38e5c`. It is a candidate for migration, not yet a qualified toolchain.

## Sync policy

1. Review upstream commits and dependencies before importing.
2. Merge on a dedicated integration branch; never force-update the default branch to discard OS work.
3. Build the new toolchain separately. Keep the historical trusted lab and its hashes unchanged.
4. Replay all relevant positive and negative checks, re-establish model and exact-image binding, and review changed trust assumptions.
5. Update the trust policy only when evidence supports it.

Inherited GitHub workflows, including upstream deploy and merge tooling, remain in the repository for source history and upstream synchronization. **Do not enable inherited automation indiscriminately on this independent fork.** The RattleOS repository check is a separate workflow with read-only permissions. No fork-wide Actions enablement or auto-merge is assumed.
