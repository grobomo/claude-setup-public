# Job: set-transcript-retention
<!-- Index: Job set-transcript-retention || daily cap on how long Claude keeps transcripts (#4360) -->

- Does: runs modules/claude/claude-user/set-transcript-retention.sh for the account's HOME; it sets the transcript retention key to 7 days when the key is missing, and keeps a value the owner set.
- When: daily (86400 s, timeout 2 m) from run-cleanups.sh; worker accounts get it from tools/run-worker-start-prep, at most once per 24 h.
- Reads/writes: reads and writes the account's Claude settings file only.
- Log: the cleanups log; see wiki/rca/0100-transcript-cap-only-at-first-run.md.
- Turn off: delete the set-transcript-retention line in modules/monitoring/cleanups/run-cleanups.sh.
