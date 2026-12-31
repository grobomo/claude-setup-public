# Job: post-assign-progress
<!-- Index: Job post-assign-progress || daily progress post on the assign card (#4270) -->

- What it does: once a day (10:15 Chicago) posts a short progress note on the assign card: VPS setup cards closed, open, in Verify, waiting in Pending approval, the next Queued one, and PRs merged in the last 24 h. Text goes through the claim gate (poster post-assign-progress), then `secretary say`.
- Runs: clock user job `modules/clock/user-jobs.d/post-assign-progress.json` runs `tools/post-assign-progress`.
- Reads/writes: board cards (read); the day of the last post in its state file, so a second run the same day does nothing.
- Evidence (#4357): each run keeps one file under the state dir's kept-output with a row per counted VPS card (number, state, status), a row per counted PR (title, mergedAt) and the summary lines word for word. Each count line of the post is an exact copy of its kept line plus `(evidence 1)`, so check-claims clears it in code with no model call. The kept file is the first Evidence entry, ahead of the assign card; recount from its rows.
- Check: `tools/post-assign-progress --dry-run` prints the text, no post, no state change.
- Turn off: delete the job file; `--force` posts again the same day.
- Why: RCA 0087, decision 0290. Card: #4270.
