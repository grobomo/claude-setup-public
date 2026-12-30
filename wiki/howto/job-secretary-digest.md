# Job: secretary-digest
<!-- Index: Job secretary-digest || daily digest of the asks the daily cap held back (#2085) -->

- Does: runs `secretary digest`: posts the asks that `secretary say` held back at the daily cap (ASK_DAY_MAX, default 15 new asks a day, exit 4) as one comment with one line each, then empties the queue file.
- When: daily at 09:00 America/Chicago from clock-user-jobs (timeout 120 s).
- Reads/writes: reads and removes STATE/ask-digest.jsonl; writes one row to the secretary outbox, posted by the next relay. Target: SECRETARY_DIGEST_TARGET (OWNER/NAME#N), else the P0 card; with neither it keeps the queue and fails.
- Log: its output line in the clock job log ("digest of N ask(s) queued", or nothing when the queue is empty).
- Turn off: delete modules/clock/user-jobs.d/secretary-digest.json; held asks then stay in the queue file.
