# weekly-report: one timer for the report jobs
<!-- Index: weekly-report timer (report jobs folded) || #1864, Phase 6 step 6b -->

Phase 6 step 6b of wiki/plans/rebuild-phase-6.md (#1864, part of #1728). Five report timers became one: `weekly-report.timer` fires at every old slot; `weekly-report.service` runs `run-weekly-report.py` under one `flock`; the runner runs each enabled job whose own schedule had a slot since its last run, in turn. A failed job does not stop the next one; any failure makes the service fail, and `OnFailure=weekly-report-failed.service` logs it (Phase 5 swaps in the pain signal).

| job | when (old timer) |
|---|---|
| daily-reflection | 05:00 Chicago |
| post-security-digest | 07:00 local |
| major-digest | 08:00, 18:00 Chicago |
| weekly-process-note | Mon 08:00 Chicago |
| review-rcas | Sun 09:00 Chicago |
| weekly-reflection | Sun 06:00 Chicago |
| monthly-reflection | 06:00 Chicago |
| yearly-reflection | 06:00 Chicago |

The three reflection jobs are new (#2230, no old timer). The monthly and yearly ones fire daily; `run-periodic-reflection.py` skips all days but the 1st (yearly: 1 January). daily-reflection now first runs `friction_trend.py record` and `check --post`.

Commands, env files and timeouts are the old units' (`run-weekly-report.py --list`). The security digest keeps its memory cap (#361) through `systemd-run --user --scope`.

Install: each job's own installer calls `install-weekly-report.sh JOB`: copies the three units, writes `~/.config/claude-setup/weekly-report.d/JOB`, removes the job's old timer. Undo: `install-weekly-report.sh --off JOB` (the last job off removes the units). State: `~/.local/state/claude-setup/weekly-report/JOB.last`. A job with no stamp yet waits for its next slot. Run one now: `run-weekly-report.py --now JOB`.

Dropped on purpose: `RandomizedDelaySec` of three old timers (one run at a time now, so jitter has no load to spread).

Parts:

- `weekly-report.timer`: fires at every old slot.
- `weekly-report.service`: runs the runner under one `flock`.
- `weekly-report-failed.service`: `OnFailure=` unit; logs a failed run.
- `run-weekly-report.py`: the runner; runs each job that is due.
- `install-weekly-report.sh`: copies the units and adds or removes one job.
- `tests/`: tests for the runner and installer.

Test: `bash modules/claude/weekly-report/tests/test_weekly_report.sh`.
