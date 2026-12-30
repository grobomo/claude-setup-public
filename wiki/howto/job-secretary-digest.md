# Job: secretary digest (secretary-digest)
<!-- Index: Job secretary-digest || Daily digest of the asks the daily cap held back (#2085) -->

- What it does: once a day it posts one comment with a line per ask that `secretary say` held because the day's cap (ASK_DAY_MAX, default 15) was reached, then empties the held file. Decision 0293.
- When: clock job `modules/clock/user-jobs.d/secretary-digest`, 09:00 America/Chicago, timeout 120 s. It runs `tools/secretary digest`.
- Reads/writes: reads and empties `STATE/ask-digest.jsonl`; posts to SECRETARY_DIGEST_TARGET, else the P0 card.
- Log: the clock log; a failure is a job.failed line in the master log.
- Turn off: remove the job file; held asks then stay in the file. Run by hand: `tools/secretary digest`.
- Card: #2085.
