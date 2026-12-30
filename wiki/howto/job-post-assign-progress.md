# Job: post-assign-progress
<!-- Index: Job post-assign-progress || daily progress post on the assign card (#4270) -->

- What it does: once a day (10:15 Chicago) posts a short progress note on the assign card: VPS setup cards closed, open, in Verify, waiting in Pending approval, the next Queued one, and PRs merged in the last 24 h. Text goes through the claim gate (poster post-assign-progress), then `secretary say`.
- Runs: clock user job `modules/clock/user-jobs.d/post-assign-progress.json` runs `tools/post-assign-progress`.
- Reads/writes: board cards (read); the day of the last post in its state file, so a second run the same day does nothing.
- Check: `tools/post-assign-progress --dry-run` prints the text, no post, no state change.
- Turn off: delete the job file; `--force` posts again the same day.
- Why: RCA 0087, decision 0290. Card: #4270.
