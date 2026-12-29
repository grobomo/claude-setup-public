# Job: weekly-deep-review
<!-- Index: Job weekly-deep-review || Sunday deep review of a frozen rc tag, one card per finding (#3968) -->

Status: built (#3968). Code: `modules/clock/user-jobs.d/weekly-deep-review`, then `tools/run-deep-review`.

- What it does: on Sunday, freezes a tag `v0.0.0-rcYYYYMMDD` of origin/main and starts `tools/run-deep-review TAG` as the transient user unit `weekly-deep-review` (flock-guarded), then returns at once. The review gives each module one fresh subagent and reads the tag, never the live tree. At most 3 not-yet-done modules per run, so a big review spreads over days.
- When: the job runs daily at 03:30 America/Chicago and exits at once unless it is Sunday (the clock has no weekday option).
- Reads: the git tag. Writes: one board card per finding (Parked, label by-claude) and one line per finding in `wiki/releases/vX.Y.Z-audit.md` (left uncommitted; the release flow commits it), plus a state file of done modules.
- Log: the unit's journal (`journalctl --user -u weekly-deep-review`) and the cleanups journal for the launcher line `weekly-deep-review: not Sunday`.
- Turn off: remove `NAME.json` from `modules/clock/user-jobs.d/` in a reviewed PR (the clock lists jobs by their json file); nothing else needs a stop.
- Card: #3968; the review tool is #1299 (decision 0115).
