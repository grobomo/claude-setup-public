# Job: post-pinned-progress
<!-- Index: Job post-pinned-progress || daily progress post on the pinned card (#4270) -->

- What it does: once a day (10:15 Chicago) posts a short progress note on the pinned card: VPS setup cards closed, open, in Verify, waiting in Pending approval, the next Queued one, and PRs merged in the last 24 h. Text goes through the claim gate (poster post-pinned-progress), then `secretary say`.
- Runs: clock user job `modules/clock/user-jobs.d/post-pinned-progress.json` runs `tools/post-pinned-progress`.
- Reads/writes: board cards (read); the day of the last post in its state file, so a second run the same day does nothing.
- Check: `tools/post-pinned-progress --dry-run` prints the text, no post, no state change.
- Turn off: delete the job file; `--force` posts again the same day.
- Why: RCA 0087, decision 0290. Card: #4270.
