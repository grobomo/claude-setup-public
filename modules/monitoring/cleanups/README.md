# cleanups: one timer for the housekeeping jobs
<!-- Index: cleanups timer (#1861) || one minutely timer runs disk, scratch, podman, cards, memory jobs -->

Phase 6 step 6b-1 (#1861, part of #1728). `cleanups.timer` fires every minute; `cleanups.service` runs `run-cleanups.sh` under one `flock -n`. The script runs each job whose cadence is due (stamp files in `~/.local/state/claude-setup/cleanups/`), one after the other. A failing job does not stop the rest; the script then exits 1 and `OnFailure=cleanups-failed.service` logs which jobs failed.

Jobs and cadence: snapshot-disk-fill 1 min, log-memory-hogs 2 min, check-disk-usage 15 min, archive-done-cards daily, clean-claude-scratch daily, janitor daily (#3975: old files to a purgatory, see modules/monitoring/janitor), set-transcript-retention daily (#4360: `set-transcript-retention.sh` for this account's HOME: sets cleanupPeriodDays 7 when absent, deletes `.jsonl.gz` older than 7 days, decision 0287; accounts without this timer get it from `tools/run-worker-start-prep`, once a day), prune-podman-images weekly, prune-unpinned-images weekly (#4151: `tools/prune-unpinned-images --apply` removes podman images no file under modules/ or tools/ names; see wiki/howto/job-prune-unpinned-images.md), clean-own-tmp moved to the clock user jobs (#2545; workers still run it at each run start from route-start), clock-user-jobs 15 min (#2536: runs `modules/clock/user-jobs.d`). Each has its own `timeout`.

A failed job is due again after min(period, 3600 s) (#2001).

Changes from the old timers: no RandomizedDelaySec or Persistent= (a missed daily job runs at the next minute after a boot, because its stamp is old); per-job MemoryMax= is gone.

Test: `bash modules/monitoring/cleanups/tests/test_cleanups.sh`.
Undo: `systemctl --user disable --now cleanups.timer`.

## Parts
- `cleanups.timer`: fires every minute.
- `cleanups.service`: runs `run-cleanups.sh` under one flock.
- `cleanups-failed.service`: raises a pain call when a job fails (#1861).
- `run-cleanups.sh`: runs each job whose cadence is due, one by one.
- `clock-user-jobs` job (every 15 min): runs `modules/clock/user-jobs.d` via `jobs.py --run-due` (#2536, decision 0190). It starts detached as transient unit `clock-user-jobs-run` (systemd-run --no-block, RuntimeMaxSec=25m, flock -n on its own lock), so run-cleanups returns at once and the 1-min lane never waits for it; a run still active means the tick is skipped with one line (#2655, decision 0205). Any inline job over 30 s prints `cleanups: job NAME took N s`.
- `tests/`: `test_cleanups.sh`, the module test; `test_cleanups_failed_master_log.sh`, the OnFailure master-log line.

Pacing (decision 0247): a job's own period above is its cadence only; others wait on a 1-min lane or act on an event, never on the slow clock lane.
