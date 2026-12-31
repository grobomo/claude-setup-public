# Job: set-transcript-retention
<!-- Index: Job set-transcript-retention || daily cap on how long Claude keeps transcripts (#4360) -->

- Does: runs modules/claude/claude-user/set-transcript-retention.sh for the account's HOME; it sets the transcript retention key to 7 days when the key is missing, and keeps a value the owner set.
- When: daily (86400 s, timeout 2 m) from run-cleanups.sh; worker accounts get it from tools/run-worker-start-prep, at most once per 24 h.
- Reads/writes: reads and writes the account's Claude settings file only.
- Log: the cleanups log; see wiki/rca/0100-transcript-cap-only-at-first-run.md.
- Check: `bash tests/live/check-transcript-retention.sh [HOME_DIR]` tests the effect (#4368): `cleanupPeriodDays` is in the settings file and no `.jsonl.gz` under `.claude/projects` is older than 8 days (cap 7, one day of slack). It applies the script first, so a deploy before the first daily run is no false alarm; trade-off: it can hide a daily job that never runs (#4381). The age check is not affected.
- Turn off: delete the set-transcript-retention line in modules/monitoring/cleanups/run-cleanups.sh.
