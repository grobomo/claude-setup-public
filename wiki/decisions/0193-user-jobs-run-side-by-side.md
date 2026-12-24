# 0193: clock user jobs run side by side, at most 4; the root clock stays serial (#2566)
<!-- Index: 0193 clock user jobs run side by side, at most 4 -->
Topics: deploy-and-services

Status: accepted, 2026-12-23. Part of #1728.

## Context
The user-account runner (`jobs.py --run-due`, called by cleanups.timer) ran due jobs one at a time inside one `timeout 15m` line of run-cleanups.sh. Each new job adds its full timeout to the worst tick, so a few slow jobs could make the whole line time out and skip the rest.

## Options
1. Keep serial; raise the 15 min timeout as jobs grow. Simple, but the tick slows linearly.
2. Run due jobs in a thread pool, at most N at once. Each job keeps its own flock and timeout.
3. One process per job via a shell `&`. Loses the in-process result map and pain handling.

## Choice
Option 2. `run_due(max_parallel=1)` by default, so the root clock stays serial; `--run-due` uses `CLOCK_PARALLEL` (default 4). `tick.Hub` opens a new connection per call and holds no shared state, so threads share it safely. A test (tests/clock/test_user_jobs_budget.py) keeps the worst tick (all every jobs plus the busiest 15-min slot of at jobs) under sum/4 + max <= the runner timeout.

## Why
Jobs are subprocesses, so threads only wait; 4 keeps load low on a 2-CPU host shared with workers (worker-notes #2005).
