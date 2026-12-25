# Plan: clock fast lane budget rule (#2966)
<!-- Index: Plan: clock fast lane budget rule || decision 0213, no code yet -->

Status: planned. Part of #1728 (card CZ). Decision: 0213. Reads 0198 and 0203 (not edited, not superseded).

## Problem
`tests/clock/test_user_jobs_budget.py` prints `budget: 16 jobs, sum 790s, /4 + max 160s = 357.5s, limit 360s`. The next job added to user-jobs-fast.d fails the test: a 10 s launcher adds 2.5 s, so one more fits and the second does not. Each fix so far was ad hoc (0198 set 5m, 0203 raised it to 6m).

## What the number means
Estimate = sum(timeouts)/4 + max(timeout). It uses the timeout (the worst case), not the real run time, and 4 is CLOCK_PARALLEL. The limit is the line timeout in run-cleanups.sh. Worst tick = a late job still waits for a free slot, then runs to its own timeout.

Cost today (timeouts, s): route-now 160, deadline-tick 120, task-line-writer 120, secretary 100, emit-stuck-card-lines 90, forward-browser-log 50, claude-flow 30, run-master-log-rules 30, follow-hub-events 20, and 7 launchers or tiny jobs at 10. The five biggest non-launchers hold 590 of 790 s.

## Options
1. Raise the line cap again (6m to 8m). Rejected as the rule: it only moves the wall, and the worst gap between two ticks of the lane grows (0203 rejected a third lane for the same reason).
2. Per-job cap: no fast-lane timeout above 60 s except an allowlist. Simple, but the allowlist jobs (route-now 160) are the cost, so it fixes nothing today.
3. Launcher-only rule: a fast-lane job is a launcher (timeout <= 10 s) that starts a transient unit with `systemd-run --no-block -p RuntimeMaxSec=...` (the 0203 pattern); the real work runs outside the tick. Today's big jobs are grandfathered in a named list and move to launchers one by one when the budget needs room.
4. Split by list order: a second 60 s job in the same cleanups file. Rejected: run-cleanups.sh runs lines in list order, so the worst gap is unchanged (0203).
5. Change the estimate (count real run times). Rejected for now: needs run-time data per job and weakens a guard that is cheap and safe.

## Choice: option 3, with a margin rule
- New fast-lane jobs must have timeout <= 10 s (a launcher). The test then checks this: any manifest with timeout > 10 must be in a `GRANDFATHERED` set in the test (route-now, deadline-tick, task-line-writer, secretary, emit-stuck-card-lines, forward-browser-log, claude-flow, run-master-log-rules, follow-hub-events).
- Margin: when the estimate passes 90 percent of the limit (324 s), the next card converts one grandfathered job to a launcher instead of raising the cap. Order: route-now first (it sets max), then deadline-tick, secretary, task-line-writer. The trigger has already fired (99 percent), so these conversions come before any new job.
- Raising the line cap stays possible as a last resort, with a new decision.
- 0198 and 0203 stay as they are: this adds a rule on top and changes neither choice.

## Build steps (later cards, not this one)
1. Test: refuse timeout > 10 outside GRANDFATHERED; print the percent of the limit.
2. Launcher helper script (systemd-run --no-block, fixed --unit name so a still-running unit is not started twice; verify that behaviour first).
3. Convert deadline-tick, secretary, task-line-writer, one PR each.

## Review notes and answers
Reviewer: a fresh subagent. Each note, answered:
1. 90 percent trigger already fired (357.5 s = 99 percent). Accepted: build step 3 (conversions) is a prerequisite of any new fast-lane job. Expected after converting route-now plus the three: see 2.
2. max stays 160 s while route-now is not converted. Accepted: convert route-now FIRST (max falls to 120 s, estimate 357.5 -> about 327 s with the sum term lowered by 150 s too), then deadline-tick, secretary, task-line-writer (sum 790-150+10-... recompute with the test, which prints the number). The "30 launchers" figure was loose; the test output is the source of truth.
3. A running unit makes systemd-run fail every tick. Accepted: the launcher checks is-active (or flock -n) and exits 0 with "skipped, still running"; test: start twice, exit 0, one unit.
4. Exit status and output are lost. Accepted: the unit writes a `JOB.last` file (result, time) in the state dir via ExecStopPost; no --collect for failed units.
5. "last ok" now means "launched". Accepted: documented here; a staleness check alerts when JOB.last is older than N times `every`.
6. Environment and pool. Accepted: launcher passes CLOCK_* and PATH with -E/--setenv; one converted job is run end to end under the real cleanups service; heavy units get MemoryMax/CPUQuota because they leave the 4-slot pool.
7. Test cannot tell a real launcher. Accepted: manifest flag `"launcher": true` plus a check that the command uses the helper; the test fails if a GRANDFATHERED name no longer exists, so the list only shrinks. Option 5 in limited form (a launcher counts as 2 s) is recorded as an accepted follow-up once launchers are verified, no longer plainly rejected.
8. Real problem is tick latency (a 357 s tick delays every-1 jobs). Accepted: stated here as the goal; add a step that logs each tick's real duration and flags ticks over 120 s, to calibrate the estimate.
Reddit: no access (rule 7); Stack Exchange search found no direct hit.


Sources:
- 0198, 0203 (wiki/decisions), #2641, #2596, #1728
- systemd-run(1): https://man7.org/linux/man-pages/man1/systemd-run.1.html (--no-block, --unit, -p)
- systemd.service(5) RuntimeMaxSec (cited in 0203)
- Community/search: job schedulers isolate slow jobs from a shared pool (Coravel "schedule workers") and use per-job timeouts; no source found for a shared budget across jobs. Reddit: not checked (no access); Stack Exchange search gave no direct hit.
