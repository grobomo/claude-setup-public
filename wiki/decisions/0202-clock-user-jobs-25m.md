<!-- Index: 0202 clock-user-jobs line cap 25m || below the 30min unit limit (#2623) -->
# 0202: clock-user-jobs line cap is 25m (#2623)

Topics: deploy-and-services
Status: accepted

## Context
The clock-user-jobs line in run-cleanups.sh had a 50m cap. The
cleanups.service unit has TimeoutStartSec=30min, so a 50m cap never
fires: systemd kills the whole run first and later jobs are lost
(#2625). #2607 set the 15 min tick; the worst-tick budget on main is
17 jobs, sum 3120 s, /4 + max 600 s = 1380 s, above the old 900 s.

## Options
1. 15m (900 s): below the 1380 s budget estimate, the budget test fails.
2. 25m (1500 s): above 1380 s, below 1800 s.
3. Keep 50m: above the unit limit, the cap is dead.

## Choice
25m. It is the only value tested that fits both the budget test
(tests/clock/test_user_jobs_budget.py) and the caps test
(tests/test_cleanups_line_caps_below_service_limit.sh).

## Consequences
Headroom is 120 s above the estimate. A new long clock job may need
a lower timeout, not a higher cap; the budget test will say so.
