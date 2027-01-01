# Job: write-hand-chores-fact
<!-- Index: Job write-hand-chores-fact || daily clock job saving the manager hand-work count for session facts (#4688) -->

- Does: runs tools/count-hand-chores --fact and saves the one-line result; show-session-facts.sh prints it and marks it STALE after 36 h.
- When: daily at 06:00 America/Chicago from clock-user-jobs (timeout 120 s).
- Reads/writes: reads the manager's project transcripts; writes ~/.local/state/claude-setup/hand-chores.fact (temp file, then mv).
- Log: its output line in the cleanups log.
- Turn off: delete modules/clock/user-jobs.d/write-hand-chores-fact.json. A failed count keeps yesterday's line.
