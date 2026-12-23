# 0190: Clock user jobs run as a cleanups job, no new keep timer (#2536)
<!-- Index: 0190 Clock user jobs run by cleanups.timer || changes the runner in 0189 -->
Topics: workers

Status: accepted, 2026-12-23. Part of #1728. Changes the runner part of 0189 (a user service + timer pair).

## Context
0189 chose a user unit pair to run user-jobs.d. A new timer is one more keep timer, and X2 caps keep timers at 12 (0167, tests/test_timer_count.sh). cleanups.timer already runs minutely as the claude user and runs jobs on their own cadence.

## Options
1. clock-user-jobs.service + .timer (0189): 13 keep timers, breaks the cap.
2. Raise the cap to 13: more to watch.
3. A cleanups job that calls `jobs.py --run-due`. Chosen (manager answer on #2536).

## Choice
- `run-cleanups.sh` job `clock-user-jobs 900 10m`: env CLOCK_JOBS_DIR=REPO/modules/clock/user-jobs.d, CLOCK_STATE_DIR=STATE/claude-setup/clock-user-jobs (STATE: XDG_STATE_HOME or ~/.local/state, the same base as cleanups).
- `jobs.py --run-due`: no hub answering -> one stderr pain line, exit 0.
- No service, timer, installer or timers.tsv row. The rest of 0189 (user-jobs.d, root jobs stay in jobs.d) stands.
