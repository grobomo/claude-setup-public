# 0021: gitleaks in CI for secret patterns (card #51 part 2)
<!-- Index: 0021 gitleaks in CI for secret patterns (proposed) -->

Status: accepted (user on card #51, 2026-12-07: "1. Ok"). Proposed
by Claude 2026-12-06.

## Context
Card #51: scan every push for secrets and personal data. Part 1 (own
script `tools/scan-for-private-data.py`) is live: deny-list, emails,
IPs, and 5 secret patterns. The user approved trying gitleaks for
secret patterns, after a rule-6 review.

## Rule-6 review (checked 2026-12-06)
- Source: github.com/gitleaks/gitleaks, created 2018-01-27, ~31.6k
  stars, last push 2026-11-25, not archived (GitHub API). MIT license.
  Also packaged in Debian (8.26.0 in testing, 2026-03-14).
- Status: README says "Gitleaks is feature complete. Future releases
  will be security patches only." The author is "shifting my focus to
  Betterleaks". Rules no longer grow; security fixes continue.
- Latest release: v8.30.1, 2026-03-21. Assets include
  `gitleaks_8.30.1_checksums.txt`; no signature or attestation asset,
  so integrity = our own pinned SHA-256 over a TLS download.
- Official Action (gitleaks/gitleaks-action): license changed from MIT
  (since v2.0.0) and organizations need a license key. Not portable for
  people who copy this repo (rule 8). Not used.
- Permissions: runs in CI only, reads the checkout, no token, no network
  after download. Nothing installed on the server.
- Community opinion (Reddit): not checked; the reddit tool is for
  interactive sessions only and this was an unattended run.
  Vendor/affiliate comparison blogs (not independent) call gitleaks the
  fast CI gate and TruffleHog the deeper, verifying scanner.

## Options
A. gitleaks binary v8.30.1 in CI, downloaded from the release, SHA-256
   pinned in the workflow, run on the checkout. Mature rules (~150).
B. Betterleaks (the author's successor): too new to judge; revisit later.
C. Own script only (5 secret patterns). No dependency, less coverage.

## Proposal
A, with the own script kept for the deny-list, emails and IPs. Update
policy: check gitleaks security releases monthly (dependencies.md).

## Choice
A. Built 2026-12-07: a step in `.github/workflows/scan-private-data.yml`
downloads v8.30.1, checks the pinned SHA-256 (a wrong hash fails the
step, tested), and runs `gitleaks dir --redact`. Nothing runs on the
server.
