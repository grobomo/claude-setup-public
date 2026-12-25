# review-rcas

Weekly RCA review (#524, part of #224; plan: [wiki/plans/health-checks.md](../../../wiki/plans/health-checks.md), "Periodic RCA review").

`review-rcas.py` gives all `wiki/rca/*.md` pages to `claude -p` (Sonnet, read-only tools Read/Grep/Glob, memory-capped scope: the `stage` wrapper of `modules/claude/daily-reflection/run-daily-reflection.py`) and asks for JSON: pages grouped by cause class. Plain code then decides, not the model:
- a class with 2+ distinct, existing RCA pages becomes one Queued card "process change: CLASS" that links the pages;
- no card if an open card with that title exists, or if every page of the class was proposed in an earlier run (`proposed.json`; the model names classes differently from week to week);
- a weekly summary (`summary.md`, posted with `tools/secretary say` if `REVIEW_ISSUE=OWNER/NAME#N` is set);
- cost appended to `costs.log` (same format as daily-reflection).
- master log (#2923, part of #1728), part `cards`: `rca.opened` (level 1) when a card is made; `rca.overdue` (level 2) when a process-change card has been open more than 14 days (`opened.json` keeps when it was first seen open). Best effort: a failing `tools/master-log` changes nothing (env `MASTER_LOG_CMD` replaces it in tests).
It never edits files in the repo. While `STOP-ALL` exists it starts no Claude.

State: `~/.local/state/claude-setup/review-rcas/` (one folder per day, `costs.log`, `proposed.json`, `opened.json`).

## Files
- `review-rcas.py`: runs Sun 09:00 America/Chicago as a job of `weekly-report.timer` (#1864)
- `install-review-rcas.sh`: turns on the weekly job.
- `tests/`: `test_install_review_rcas.sh` and `test_review_rcas.sh`.
  `test_review_rcas_master_log.sh` covers the master-log lines. `test_review_rcas.sh` uses fixture RCAs, fake claude and board.

## Turn it on (the PR does not)
Turns on the review-rcas job of `weekly-report.timer` (#1864) (#1346: this was a manual copy step before and was never done). The optional argument ISSUE is OWNER/NAME#N, the summary issue.
```
cd modules/monitoring/review-rcas
sh install-review-rcas.sh [ISSUE]
```
Same as the argument: write `REVIEW_ISSUE=OWNER/NAME#N` to `~/.config/claude-setup/review-rcas.env`.
Dry run: `python3 -I modules/monitoring/review-rcas/review-rcas.py --out /tmp/rr` (makes cards for real).
Undo:
```
cd modules/claude/weekly-report
I=install-weekly-report.sh
sh $I --off review-rcas
```
