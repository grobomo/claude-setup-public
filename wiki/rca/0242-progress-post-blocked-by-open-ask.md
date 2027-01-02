# RCA: the daily VPS progress post stopped for good under an open ask (#5007)
<!-- Index: RCA: daily progress post blocked by an open ask || fixed in #5007, part of #1728 -->
Topics: board-and-github workers

Found: 2027-01-01, delegate dl-ff83f254. Part of #1728.

## Symptom
- 2027-01-01 10:30 CST the clock job post-assign-progress logged job.failed "refused: would hide the open question on #1199 (its buttons)" and exited 1. assign-progress.last stayed 2026-12-31: no post that day. The user had to ask for the status (16:48 CST).
- Only a level 2 master-log row was written. No card, no alarm.
- The open ask was a "How to test #1199" comment whose 3 steps asked the user to run server commands.

## 5 whys
1. Why no post? `secretary say` refuses a comment without an ask marker while an ask is open (open_ask in tools/secretary, #177), and the job called it with no marker.
2. Why no path around it? The script was written for a card with no ask; it never read the open ask, and the refusal text itself names the way out (repeat the marker).
3. Why did the failure raise nothing? The clock runs user jobs with a pain per failure, but each failure merges under one fingerprint and nothing said "this job failed twice in a row". A daily job that fails once a day looks like noise for a day.
4. Why did the ask block forever? The user is always unavailable, and the ask asked for server checks they cannot do.
5. Why was a server-step ask allowed? check-no-user-test-path only finds the text "How to test" in code. The steps come from a PR body, and grade-worker-pr only checked the section exists and has no code fence. Nothing read what the steps said (rule 2026-12-30, #4137).

## Options
Reddit: not asked (internal state). A: edit the previous daily comment (needs a new secretary verb, and the ask still sits above it). B: `say --decided` over the ask (hides its buttons, manager-only). C: repeat the ask marker in the post (chosen: the refusal's own documented way, the ask stays last-visible, no new verb).

## Fix
- tools/post-assign-progress asks `secretary open-ask` and appends the marker to its text (test: post lands, marker last).
- modules/clock/jobs.py counts consecutive failed runs per job (STATE/NAME.fails); the 2nd in a row raises a clock-job-repeat pain (fingerprint per job) through the existing pain route. A good run resets.
- tools/grade-worker-pr --preflight refuses a How to test step that names a tools/ wiki/ modules/ tests/ path, a check-* command, grep, cat, ssh, systemctl, journalctl, sudo, or a .sh/.py/.log file.
- Mutants: no marker, no reset, check off: each fails a test.
- Not done here (needs the live board, not a worker clone): steps 4 and 5 of the card, closing the 22:30Z ask with worker output. Proof signal: #1199 shows a daily post dated the fix day with the ask still last.

## System that prevents it
Enforced by: tests/clock/test_jobs.py, tests/test_post_assign_progress.sh, tests/test_grade_worker_pr_howto_server.sh
Proof signal: clock jobs failed 2 runs in a row with no pain: 0
