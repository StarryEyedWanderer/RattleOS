# Security and proof soundness

## Supported status

RattleOS is a development-only, QEMU research prototype, not a supported production OS. There is no security-certified release or guarantee of compatibility with physical machines. The original Rattle toolchain also describes known trust assumptions and limitations.

Treat a false proof being accepted, a proof-to-bytes mismatch, a grant exceeding the proven bound, an admission bypass, cache confusion, or unauthorized executable mapping as a security/soundness issue even if it has no demonstrated exploit.

## Reporting

Do **not** publish exploitable details, private data, secrets or proof-forging inputs in a public issue. If GitHub's private vulnerability reporting is available, use the [private vulnerability report form](https://github.com/StarryEyedWanderer/RattleOS/security/advisories/new). If it is unavailable, open a minimal public issue asking for a private reporting channel, without the details, and wait for a maintainer to establish one.

A useful private report includes the project commit, toolchain hashes, environment, expected guarantee, observed failure, and smallest safe reproduction. Distinguish a checker soundness issue from a missing assumption or unmodeled physical effect.

For a flaw in inherited Rattle/AnTT rather than RattleOS itself, follow [Open Rattle's reporting guidance](https://github.com/openrattleorg/rattle/blob/main/SECURITY.md). The corresponding policy at the fork snapshot is preserved in [the archived upstream security policy](https://github.com/StarryEyedWanderer/RattleOS/blob/cbd7943285c3ff3d7109b1c7038c316fc2039a63/SECURITY.open-rattle.md).

Do not interpret documentation or CI passing as a production security claim. See [the current assurance boundary](rattleos/docs/ASSURANCE.md).
