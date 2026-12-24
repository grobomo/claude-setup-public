# 0199 Raise the clock-user-jobs line limit to 25 min (#2596)
<!-- Index: 0199 clock user jobs line limit || accepted -->
Topics: deploy-and-services

Status: accepted 2026-12-23. Part of #1728 (Plan 74, card J).

## Context
The `clock-user-jobs` line in run-cleanups.sh has a 15m limit. As jobs fold into user-jobs.d, the worst tick estimate (sum of timeouts / CLOCK_PARALLEL + largest timeout) grew past 900 s: 990 s on main since #2587, 935 s after 0198 moved secretary out. tests/clock/test_user_jobs_budget.py fails.

## Options
- Raise the line limit to 25m (chosen).
- Cut job timeouts (rejected: the timeouts match what each job needs, e.g. snap-live-app 400 s; a cut turns slow runs into failures).
- Raise CLOCK_PARALLEL (rejected: more jobs at once means more load on a small server and more chance of jobs fighting over gh rate limits).

## Choice
Option 1: 25m (1500 s). It stays under `TimeoutStartSec=30min` in modules/monitoring/cleanups/cleanups.service, so systemd never kills the whole cleanups run first. snap-live-app goes back to its 400 s timeout. Other job timeouts and CLOCK_PARALLEL stay as they are.

## Why
One number changes, the budget test passes again (935 s <= 1500 s) and leaves room for more folded jobs. A mutation putting 15m back makes the test fail.
