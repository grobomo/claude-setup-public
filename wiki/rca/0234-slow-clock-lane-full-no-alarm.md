# RCA: slow clock lane full with no alarm (#4966)
<!-- Index: RCA 0234: slow clock lane full, no alarm || fixed in #4966, part of #1728 -->

Found: 2027-01-01, delegate dl-13ede7c8. Part of #1728.

## Symptom
PRs that add a slow-lane job failed test_real_dir_fits one by one: PR 4321 (1515 s of 1500 s, 101%), PR 4342 (1502.5 s, 100%), PR 3990 earlier. Today origin/main printed 81%, but the real worst tick (the 17:30 Chicago slot with audit-manager-day) was 3600/4 + 600 = 1500 s: exactly full.

## Cause chain
1. The budget is sum/4 + max over the worst 15-min tick.
2. worst_tick picked the "at" slot with the biggest sum, not the biggest estimate. audit-manager-day (600 s, the only job over 300 s) sits alone in its slot, so a busier-by-sum slot won and the printed number hid the true 100%.
3. Its 600 s timeout was the max term: one long job cost as much as four jobs of the same size.
4. The test only fails; nothing warns before 100%, so the lane filled silently and the next PR hit the wall alone.
5. Each failing PR fixed itself (lesson 4528: 10 s launcher) and nobody owned the lane's total.

## Why the system allowed it
A capacity check with one threshold (fail) and no owner: no early signal, and a wrong worst-case pick.

## Fix
- worst_tick picks the slot by the estimate (modules/clock/lane_budget.py).
- audit-manager-day is a detached launcher (timeout 30 s; the run keeps a 600 s cap), like ux-walk-trigger. True worst tick now 1215 s (81%).
- Clock job check-clock-lane-room (fast lane, daily) raises pain clock_lane_full for a lane over 90% (decision 0349).
- test_real_dirs_have_room fails a PR that pushes a lane over 90%, with 10% still free.

## Not measured
Step 2 of the card (real run times from the clock logs) was not possible: the worker account cannot read the live master log. Cutting timeouts to measured times is left for a later card.

## System that prevents it
Enforced by: tests/clock/test_user_jobs_budget.py (room test, estimate pick) and tests/test_clock_job_check_clock_lane_room.sh
Proof signal: PRs failing test_real_dir_fits per week: 0
Check: bash tests/test_clock_job_check_clock_lane_room.sh
