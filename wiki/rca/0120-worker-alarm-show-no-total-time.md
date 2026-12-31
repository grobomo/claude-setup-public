# RCA: worker-alarm show can pass the office watchdog's 60 s cap: each cal...
<!-- Index: RCA: worker-alarm show can pass the office watchdog's 60 s cap: each cal... || #4537 -->

## Symptom
worker-alarm show can pass the office watchdog's 60 s cap: each call has its own timeout and a failed meter run is not cached

## Timeline
Per-call caps: the busy meter 60 s, each gh call 20 s, drift 60 s, ps 10 s. The office watchdog runs show with a 60 s cap (check-office.py:308). Not measured per call here: the planner's card asked for it; the new test with a 10 s stub meter shows the old code would run it to its own cap.

## Cause chain (5 whys)
1. show passed the watchdog cap. 2. Calls ran one after another, each with its own cap; they add up (60+20+20+20+...). 3. No total time for a run. 4. A failed or timed-out meter run was not stamped in the cache, so every show retried the 60 s meter. 5. Each timeout was chosen alone, never against the caller's cap.

## Why tests missed it
No test used a slow meter or a short total time; stubs returned at once.

## Why nobody noticed sooner (missing alarm?)
The watchdog kills a slow show quietly. Not checked: whether any alarm names it.

## Fix
One deadline per run (ALARM_TOTAL_S, default 45): each gh, ssh and meter call gets the time left; a call with none left is skipped and named in one line. A failed meter run is stamped in the busy cache (marked stale), so later runs inside ALARM_BUSY_TTL reuse the old rows. One shared deadline beats smaller per-call caps: the sum stays bounded however many calls run.

## Prevention
tests/test_worker_alarm_busy.sh TT1-TT5 (slow stub meter, total 5 s; a mutant without the stamp fails TT3).
