# Job: score-user-messages
<!-- Index: Job score-user-messages || scores user messages pain/neutral/pleasure and writes private rollups (#4446) -->

- Does: scores new user messages with claude -p (tools/score-user-messages), then writes the day and week rollups (tools/rollup-user-sentiment).
- When: every 4th clock-user-jobs tick, about hourly (launcher only: timeout 20 s; the work runs detached under flock, log in score-user-messages.log, lesson 3955).
- Reads/writes: reads user messages from the project transcripts and card comments; writes only to the private state dir (mode 600): scores, user-sentiment-day.txt, user-sentiment-week.txt. Nothing is pushed.
- Log: the cleanups log; a job.failed line in the master log on failure.
- Turn off: delete modules/clock/user-jobs.d/score-user-messages.json.
