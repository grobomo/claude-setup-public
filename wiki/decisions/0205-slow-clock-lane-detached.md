# 0205 Start the 15-minute clock lane detached (#2655)
<!-- Index: 0205 slow clock lane detached || accepted -->
Topics: deploy-and-services

Status: accepted 2026-12-24. Part of #1728.

## Context
Decision 0198 put the 1-min lane (`clock-user-fast`) first in run-cleanups so "a slow job never delays it". The gap: that holds only inside one tick. `clock-user-jobs` (the 15-min lane) ran inline for 4-6 min, the cleanups service stayed active, and systemd does not start a unit that is already active, so the next minute ticks were dropped. The 1-min lane stalled 4-6 min about every 16 min.

## Options
- Start the 15-min lane as a transient unit with `systemd-run --user --no-block`, capped by `RuntimeMaxSec`, under `flock -n` on its own lock; skip while it is active (chosen; same shape as modules/phase5/start-clock-job, decision 0203).
- A separate timer and service for the 15-min lane (rejected: #1728 folds timers into the clock).
- Run it in the background with `&` (rejected: the service's cgroup kills it when the main process exits, and no cap or status).

## Choice
run-cleanups starts every job named in CLEANUPS_DETACH (default `clock-user-jobs`) as unit `NAME-run` and returns at once. A failure to start counts as a failed job. Inline jobs over 30 s print one line, so the next stall is visible in the journal.

## Why
Smallest change that makes the 1-min lane independent of slow work; RuntimeMaxSec caps the run (TimeoutStartSec does not, 0203). A failure inside the detached run no longer reaches cleanups OnFailure=; jobs.py records each job's own result.
