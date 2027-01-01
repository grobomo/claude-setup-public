<!-- Index: clock/user-jobs.d README || user-account clock jobs, run by cleanups.timer (#2536) -->
# Clock user jobs

Jobs that need the claude account (its HOME, gh login, writable home) go here. Root jobs stay in [../jobs.d](../jobs.d/README.md): the root clock has no HOME for that account and a read-only home (ProtectSystem=strict), decision 0189.

`cleanups.timer` runs this dir: `run-cleanups.sh` has the job `clock-user-jobs` (every 900 s, 50 min timeout, #2613), which calls `jobs.py --run-due` with CLOCK_JOBS_DIR set to this dir and CLOCK_STATE_DIR to `~/.local/state/claude-setup/clock-user-jobs` (decision 0190, #2536). No 13th keep timer.

Format: the same as jobs.d (an executable NAME plus NAME.json with `every` and `timeout`). One tick here is one cleanups run of this job, so `every: 1` means each 15 min.

No hub answering: each pain is one stderr line (in the cleanups journal) and the run exits 0.

Each job says what it does on its line 2 (`# Clock user job (#N): ...`), so adding a job never edits this README (#2567; `tests/test_readmes_name_their_parts.sh` mode `jobs` checks it). To list them: `CLOCK_JOBS_DIR=modules/clock/user-jobs.d python3 -I modules/clock/jobs.py --list-jobs`. Each job has its own test, `tests/test_clock_job_NAME.sh` (dashes as underscores), with its conf in `tools/local-tests.d`.

A job that needs to run more often than every 15 min goes in the 1-minute lane, [../user-jobs-fast.d](../user-jobs-fast.d/README.md) (decision 0198).

More jobs move here in later cards.

Pacing (decision 0247): a job others wait on (planner, routing, review, replies) runs from the 1-min lane or on an event, never on the slow clock lane.

Slow-lane jobs with a weekday: `weekly-deep-review` (#3968) runs daily at 03:30 but acts only on Sunday: it freezes a rc tag of origin/main and starts `tools/run-deep-review` as a transient user unit, then returns at once (jobs.py has no weekday option, so the job checks it).

- weekly-timing-review: Wednesday timing review (#3969): one card per top slow spot, with its numbers.
- weekly-refactor-review: Friday refactor review (#3982): one card per repeated-function spot, proposing a shared helper; behavior stays the same.
- weekly-token-budget-review: Monday token budget review (#4008): top spenders, weekly percent, one card per waste sign.
- weekly-file-organizer: Saturday file organizer (#3973): one worker-ok card per project in the inventory; each run moves files with git mv after tools/check-move-references passes.
- weekly-rca-review: Tuesday RCA review (#4025): a fresh reviewer reads each new or edited wiki/rca file (sha256 kept) and files one Parked card per missing check; twins of open cards are skipped.
- check-hot-append-files: daily hot append file check (#4128, RCA 0056): one pain alarm per file that 8 or more merged PRs changed in 48 h, every change only appending lines (or map rows); split-up files are skipped; each file alarms once.
- check-delegate-late: every 15 min raises one pain per delegate pending over 60 min and logs one ledger summary line a day to delegate-measure.log (#4863, part of #4834). The filing itself is the fast-lane file-delegate-cards (#4864).
- detect-manager-wait: every minute, runs modules/pain/detect-manager-wait with PAIN_RAISE=1; each manager wait over MANAGER_WAIT_LONG_MIN raises one pain signal (#4362, RCA 0037).
- check-sudo-log-span: daily run of `modules/monitoring/check-sudo-log-span` (#4352): a short `sudo.log` span (under 24 h) writes one level 2 master-log line; the job itself exits 0.
