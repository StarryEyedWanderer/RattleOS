# Working on RattleOS

RattleOS is a QEMU-only research project targeting mandatory, machine-checked behavioral, failure, effect and resource contracts for executable admission. Follow [CONTRIBUTING.md](CONTRIBUTING.md), [SECURITY.md](SECURITY.md) and the [assurance registry](rattleos/docs/ASSURANCE.md).

- Keep OS research in `rattleos/`. Work on the compiler or proof checker in focused, separately reviewable changes when that is necessary.
- Maintain historical milestone scripts and proof identities; update an experiment by adding a new revision with explicit evidence.
- Never bypass proof checking, reduce resource obligations, weaken artifact identity, or silently fall back to unproved execution to make an experiment pass.
- Distinguish theorem replay, static source checks, QEMU tests and unmodeled assumptions. Do not claim proof of an entire kernel from a verified function.
- Run `python3 rattleos/tests/check_repository.py` before submitting; for execution changes, report relevant positive and negative evidence and toolchain identities. This static check alone is not a proof.
- Limit boot and disk tests to dedicated virtual hardware, not physical devices or untrusted workloads.
- Follow the disclosure and attribution rules in the contribution guide. Report security/soundness concerns privately.

The upstream source trees are preserved; upstream-specific project policies and automation are archived. See [UPSTREAM.md](UPSTREAM.md) before importing anything from the reference branch. No prior upstream promise of auto-merge or unattended review applies here.
