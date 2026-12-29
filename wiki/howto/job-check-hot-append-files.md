# Job: check-hot-append-files
<!-- Index: Job check-hot-append-files || daily alarm for append-only files that many PRs edit (#4128) -->

- Does: reads the last 48 h of origin/main; a file that 8 or more commits changed, all append-only, raises one pain signal (kind hot_append_file). Files already split into a directory are skipped; each file alarms once.
- When: daily at 05:15 from clock-user-jobs (timeout 120 s).
- Reads/writes: reads git history; keeps a state stamp and a per-file key.
- Log: its output line in the cleanups log ("would raise" lines in dry run).
- Turn off: PAIN_RAISE is unset by default, so it only prints "would raise"; delete modules/clock/user-jobs.d/check-hot-append-files.json to stop it.
