# Contributing to RattleOS

RattleOS is an early research project exploring mandatory proof-carrying execution. Contributions should improve reproducibility, precision, or assurance rather than broaden compatibility by bypassing verification.

## Find an area to work on

- [Roadmap](rattleos/ROADMAP.md) — proposed milestones and current work.
- [Architecture](rattleos/docs/ARCHITECTURE.md) — how the development labs relate.
- [Assurance](rattleos/docs/ASSURANCE.md) — known limitations and what is actually proved.
- [Issues](https://github.com/StarryEyedWanderer/RattleOS/issues) — reproducible build failures, documentation and research proposals.

Use a topic branch and one focused pull request per change. For a large design or contract change, open a proposal before implementing it. Keep OS-specific changes under `rattleos/` where practical. Improvements to the language/compiler itself should generally be separate changes that can be proposed to Open Rattle.

## Evidence and review

Before submitting:

```bash
python3 rattleos/tests/check_repository.py
```

For executable changes, include exact compiler/checker identities, source and logic identity, theorem output, resource limits, commands, expected and actual results and negative controls. For QEMU changes, give the guest/CPU configuration and sanitized logs. Never upload private paths, credentials, physical disk images, copied caches or other people's data.

- Distinguish a mathematical theorem from a passing test or proposed invariant.
- Report the trusted assumptions, native extensions, interpreter/model limits, proof holes and unverified glue.
- Negative tests must reject for the intended reason, not merely crash or fail parsing.
- Treat historical milestone artifacts as immutable; introduce a new milestone or an explicitly documented revision rather than silently changing the original source identities.
- Do not relax a grant, skip proof checking, rehash an unauthorized binary, or execute a development-only package to make a test pass.
- Do not claim a whole-system guarantee from a single verified leaf.
- AI assistance is welcome; identify the model and what it did, independently review the work, and disclose tests or proofs not run.

## The trusted base

Changes to admission policy, boot/loader logic, the machine model, proof checker, compiler, runtime, linker, proof cache, native extensions, dependency identities or hardware assumptions need a **Soundness** explanation and maintainer review. Specify what the change could invalidate and how the invariant is established. Missing evidence is a blocker, not a reason to switch to unchecked execution.

The compiler and proof-toolchain source trees are retained intact. The [original upstream contribution guide](https://github.com/StarryEyedWanderer/RattleOS/blob/cbd7943285c3ff3d7109b1c7038c316fc2039a63/CONTRIBUTING.open-rattle.md) is available in the historical snapshot. RattleOS does not use upstream's automatic merge, deployment, or issue-management bots. See [UPSTREAM.md](UPSTREAM.md). CODEOWNERS identifies the reviewer; mandatory review is a project policy rather than a claim that GitHub branch protection is enabled.

Separate vulnerability and soundness reports from normal issues; follow [SECURITY.md](SECURITY.md).

Submit only work you have the right to contribute under the applicable repository license and preserve attribution for reused code. The root [LICENSE](LICENSE) and component notices apply.
