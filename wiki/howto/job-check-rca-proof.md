# Job: check-rca-proof
<!-- Index: Job: check-rca-proof || clock job that runs each RCA's Check: line and alerts once per failing RCA (#4882) -->

What: `tools/check-rca-proof` (code: tools/rca_proof.py, clock user job `check-rca-proof`, every 6 h) reads each wiki/rca page numbered 0193 or later. In its "## System that prevents it" section a `Check:` line names one command; exit 0 means the Proof signal holds. From 1 h after the page first landed in git, the job runs it (no shell, repo root, 55 s) at most every 5 h. A failure raises ONE alert through `tools/secretary add-local alert` per RCA number; it alerts again only after the check passed in between. State: `~/.local/state/claude-setup/rca-proof.json`.

Allowed forms (a page is data): `bash tests/X.sh`, `python3 -I tests/X.py`, `tools/NAME [args]`, `grep -q TEXT FILE`, `test -f FILE`. `Check: manual WHY` (3+ words) is never run: use it only when no command can read the metric, and later replace it (`grep -l "^Check: manual" wiki/rca/*.md`).

Rule: `tools/check-rca-system` and the delegate RCA gate refuse a page from 0193 on without a valid `Check:`. `tools/check-self-change-wait` is the check for RCA 0206 (open non-draft PRs that touch the reviewer paths, older than 2 h; age is createdAt, a proxy).

Dry run: `tools/check-rca-proof --dry-run` runs every due check (it can take minutes) and writes nothing.
Test: `bash tests/test_rca_proof.sh`.
