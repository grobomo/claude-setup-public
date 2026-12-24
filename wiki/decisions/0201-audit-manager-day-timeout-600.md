<!-- Index: 0201 audit-manager-day timeout 600 || measured runs, not the #2613 ask (#2625) -->
# 0201: audit-manager-day clock job timeout is 600, not 1800 (#2625)

Topics: deploy-and-services
Status: accepted

## Context
The audit-manager-day clock job (daily 17:30 Chicago) had timeout 1800
in its manifest. #2613 asked to keep a long cap there. #2607 (the
budget work) shows the worst tick must fit the clock-user-jobs line cap
in run-cleanups.sh: sum(timeouts)/4 + max(timeout) <= line cap.
Measured runs of the job were all under 3.5 minutes.

## Options
1. Keep 1800 (the #2613 ask): a hung run holds the single clock slot
   for 30 min and raises max(timeout) in the budget.
2. 600: about 3x the slowest measured run, still far above normal.

## Choice
600. This changes the #2613 ask on purpose: the measurements do not
support 1800. If a run ever gets near 600, raise it with a new record.

## Why
A shorter cap frees the clock lane sooner after a hang and keeps the
budget (tests/clock/test_user_jobs_budget.py) under the line cap. The
line cap itself is lowered in #2623. A new test
(tests/test_cleanups_line_caps_below_service_limit.sh) keeps every
run-cleanups.sh line cap under the cleanups.service limit; until #2623
merges it lets the clock-user-jobs line stay at its current 50m.
