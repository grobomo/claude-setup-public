# Job: summarize-held-card-topics
<!-- Index: Job summarize-held-card-topics || posts a short topic summary of new manager transcript lines on the card (#4656) -->

- Does: reads new transcript lines with tools/extract-transcript-topics (no model call) and posts at most 8 lines (doing / done / filed / named) on the card the task line names.
- When: every 30 min from the fast lane (10 s launcher, the pass runs as a transient unit, 120 s cap).
- Reads/writes: reads ~/.claude/projects transcripts; keeps a mark file ~/.cache/held-card-summary.json; posts via tools/secretary say.
- Log: its output line in the cleanups log.
- Turn off: delete modules/clock/user-jobs-fast.d/summarize-held-card-topics.json.
