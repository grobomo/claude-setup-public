# Job: journal-flag-waits
<!-- Index: Job journal-flag-waits || journals worker FLAGs as manager_wait / manager_done rows (#4378) -->

- Does: runs tools/journal-flag-waits: each newly open worker FLAG on card N journals one manager_wait (item flag-N) to the hub, and its answer one manager_done, for the meter of #4067.
- When: every minute (fast lane, modules/clock/user-jobs-fast.d, every 1, timeout 10 s).
- Reads/writes: reads STATE_DIR/worker-flags.jsonl; writes STATE_DIR/journal-flag-waits.json (open items) and hub journal rows.
- Log: prints one line per row written; a refused row is a stderr line, it stops the run and is retried next minute (exit 0).
- Turn off: delete modules/clock/user-jobs-fast.d/journal-flag-waits.json.
