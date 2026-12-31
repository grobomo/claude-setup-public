# Job: score-user-messages
<!-- Index: Job score-user-messages || scores user messages pain/neutral/pleasure and writes private rollups (#4446) -->

- Does: scores new user messages with claude -p (tools/score-user-messages), then writes the day and week rollups (tools/rollup-user-sentiment).
- When: fast lane, every: 60 (hourly; launcher only: timeout 10 s; the work runs detached under flock, log in score-user-messages.log, lesson 3955).
- Reads/writes: reads user messages from the project transcripts and card comments; writes only to the private state dir (mode 600): scores, user-sentiment-day.txt, user-sentiment-week.txt. Nothing is pushed.
- Log: score-user-messages.log in the private state dir. The launcher always exits 0 (the work is detached under setsid), so a scoring failure gives no job.failed line and no pain call; it shows only in that log (#4576).
- Turn off: delete modules/clock/user-jobs-fast.d/score-user-messages.json.
