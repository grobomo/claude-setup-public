# 0058: one shellcheck version: CI pinned to the server's EPEL release
<!-- Index: 0058 one shellcheck version: CI pinned to the server's EPEL release (#329) -->

Status: accepted 2026-12-14 (card #329). The CI step lands with the workflow patch in the #329 PR (a manager push: workers lack the workflow token scope). Follows [0018](0018-epel-almalinux-altarch.md) (EPEL ShellCheck on the server). Lesson: [312 local check vs CI drift](../lessons/312-local-check-vs-ci-drift.md).

## Context
CI used whatever shellcheck GitHub's ubuntu runner image ships (0.11.0 on 2026-12-14); this server has EPEL's 0.10.0 (`rpm -q ShellCheck`: `ShellCheck-0.10.0-3.el10_0.alma_altarch`). 0.11 added SC2329, so #312 passed `tools/ship --plan` and failed CI. The runner's version also moves without notice when GitHub updates the image.

## Options
1. Pin CI to the server version (0.10.0): install the upstream release binary in CI, sha256-checked. No server change.
2. Install a pinned upstream 0.11.0 on both: CI as in 1, plus a non-distro binary on the server (outside dnf, so no signed updates and a manual rule 6 path).
3. Leave CI on the runner's version, only warn locally. Drift stays; CI moves silently.

## Choice
Option 1. `tools/install-shellcheck DIR` holds the pin (`SC_VERSION`, `SC_SHA256`), checks the sha256 before unpacking, and is the first step of every CI job that runs shellcheck. `tools/ship` reads `SC_VERSION` from it and prints `ok shellcheck X = CI pin` or a `WARN` line when the local version differs.

## Why
- Rule 6 prefers distro packages: the server keeps the signed EPEL package and dnf updates.
- Option 2 needs a manually maintained binary on the server; option 1 changes only CI.
- We lose 0.11's new checks (SC2329 and others) until EPEL ships 0.11. Then bump `SC_VERSION`/`SC_SHA256` in one file; the WARN line says when.
- Practice: the ShellCheck wiki's GitHub Actions page has a "Version Pinning" section (https://www.shellcheck.net/wiki/GitHub-Actions); PyTorch pinned after the moving "stable" tag gave nondeterministic results (https://app.semanticdiff.com/gh/strisunshinewentingwang/pytorch/commit/6b2004649169fe3735028e4737af79999520f3a9). Third-party pin actions exist (e.g. https://github.com/taiki-e/install-action) but add a dependency for a 30-line script; same reasoning as [0021](0021-gitleaks-in-ci.md). Reddit could not be checked (blocked for my tools).

## Vetting (rule 6)
- Source: github.com/koalaman/shellcheck, the upstream project (40k stars, active, not archived; `gh api repos/koalaman/shellcheck`, 2026-12-14). Release v0.10.0, published 2024-03-08 (well past the 7-day cooldown).
- Integrity: upstream publishes no checksum or signature for v0.10.0 (the GitHub asset has no digest; v0.11.0 has one). sha256 `6c881ab0698e4e6ea235245f22832860544f17ba386442fe7e9d629f8cbedf87` was computed on download 2026-12-14 (trust on first use); a web search found no independent copy. Tarball holds only LICENSE.txt, README.txt and a static `shellcheck` binary; it ran in a temp dir and printed `version: 0.10.0`.
- Permissions: runs in CI with the job's read-only token; no secrets, no network after download.
