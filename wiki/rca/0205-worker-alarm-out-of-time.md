# RCA: worker-alarm runs out of its time budget and skips checks silently
<!-- Index: RCA: worker-alarm out of time, checks skipped quietly || #4836 -->

## Symptom
tools/worker-alarm logs "out of time (ALARM_TOTAL_S)" 1 to 5 times an hour (per the card). Calls after the budget is gone (gh, git, assignments board) are skipped, so STUCK/OLD PR and P0 alarms are missing in those runs. The only trace was one trailing line that no alarm key, exit code or master-log row carried.

## Timeline
Not measured live. This worker host has no live board and no real gh (a gh shim only), and a run takes 0.17 s with no gh or board call, so no per-call timing exists here and no watchdog.log is readable. What is known from the code: the budget is 45 s (#4537); the drift check ran assignments-board with its own 60 s cap, above the whole budget, so any slow board pull could use all of it. Whether the slow call is the cold board pull (dl-0150d4e7), host swap, or gh is UNPROVEN.

Step 1 is therefore done by the fix: every call is now timed (TIMES in tools/worker-alarm) and the ALARM-BUDGET alarm prints "calls (s): NAME=SECONDS ..." for the four slowest. The first live alarm names the cause. Follow-up: read that line, then state dl-0150d4e7 or swap and comment on that job.

## Cause chain (5 whys)
1. Checks after the drift check were skipped. 2. The board call could take the whole 45 s (cap 60 s). 3. Caps were chosen per call, not as a share of the total (same root as RCA 0120). 4. A skip printed one plain line, never an alarm. 5. No test made a slow call and asked for a visible result.

## Why tests missed it
TT5 only looked for the text; no test had a slow board stub or checked the exit code.

## Why nobody noticed sooner
The skip line was not an alarm: no exit 1, no master-log, no pain item.

## Fix
1. The board call gets ALARM_DRIFT_S (default 12 s) and can be stubbed with ALARM_BOARD_CMD. 2. A drift call that times out is named in SKIPPED too (it was swallowed before). 3. A skipped check adds the alarm key alarm:budget ("ALARM-BUDGET: ... checks skipped: NAMES"): exit 1 on check, printed by show, master-log and pain like any alarm. Decision: the cold pull itself is dl-0150d4e7's; this card only bounds its damage. Rule 7 research: Reddit not reachable by a worker; see PR body for the query.

## Prevention
tests/test_worker_alarm_budget.sh B1-B5 (B1b: slow board gives a visible alarm); mutants (cap removed, alarm removed) are caught. Done when 24 h of watchdog.log have no "out of time" row without an ALARM-BUDGET alarm naming it.

## System that prevents it
Enforced by: tests/test_worker_alarm_budget.sh
Proof signal: out of time rows in watchdog.log without an ALARM-BUDGET alarm, target 0 per day
Check: bash tests/test_worker_alarm_budget.sh
