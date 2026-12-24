# 0203 Fast lane cap 6 min; long jobs run as transient units capped by RuntimeMaxSec (#2641)
<!-- Index: 0203 fast lane 6m and RuntimeMaxSec || accepted -->
Topics: deploy-and-services

Status: accepted 2026-12-24 (manager answer on #2641). Amends 0198; 0198 is not edited. Part of #1728.

## Context
Card #2641 folds the five phase 5 timers (builds, planner, review, replies ticks and the events export) into the 1-min lane of 0198. Each old service could run 2 to 15 min, far over the lane's 5 min timeout. Five 10 s launchers bring the lane's worst tick over 300 s (tests/clock/test_user_jobs_budget.py: sum/4 + max). The manager found that TimeoutStartSec does not stop a running transient unit, while RuntimeMaxSec does ("Service reached runtime time limit. Stopping.", systemd.service(5): "Configures a maximum time for the service to run").

## Options
- Raise the clock-user-fast cap from 5m to 6m; each long job is a short launcher that starts a transient unit with `systemd-run --no-block -p RuntimeMaxSec=OLD` (chosen).
- Lower the claude-route-now timeout (rejected: its 160 s cap is needed).
- A third lane (rejected: run-cleanups.sh runs lines in list order, so the worst gap stays the same).

## Choice and why
6m cap; the launcher pattern with RuntimeMaxSec. run-health-checks switches from TimeoutStartSec=30min to RuntimeMaxSec=30min, which caps its run for real.
