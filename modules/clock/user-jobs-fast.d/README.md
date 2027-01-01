<!-- Index: clock/user-jobs-fast.d README || 1-min lane for user clock jobs, run first by cleanups.timer (#2596) -->
# Clock user jobs, fast lane

The 1-minute lane of [../user-jobs.d](../user-jobs.d/README.md) (decision 0198, #2596). `run-cleanups.sh` runs it as its FIRST job, `clock-user-fast` (every 60 s, 6 min timeout, decision 0203), with CLOCK_JOBS_DIR set to this dir and CLOCK_STATE_DIR to `~/.local/state/claude-setup/clock-user-fast`. Jobs run in list order, so a slow cleanup never delays this lane.

One tick here is 1 min. A job whose old timer ran more often than every 15 min goes here, with `every` set to its old period in minutes (a 3-min timer gets `every: 3`). Slower jobs stay in user-jobs.d (one tick = 15 min).

Manifests here use only `every`, never `at`: a daily job belongs in user-jobs.d. `tests/clock/test_user_jobs_budget.py` refuses an `at` manifest here and checks the worst tick fits the 6 min timeout.

Timeout rule (#3052): a manifest here may set `timeout` at most 10 s (a missing one means 60 s, so it is refused too). Longer jobs must be 10 s launchers (see Phase 5 below). The test keeps a `GRANDFATHERED` list of the older jobs over 10 s; it fails for a new manifest over 10 s not on it, and for a listed name with no manifest (remove the name when you delete or fix the job). Never add a name to the list. The test also prints the worst-tick estimate as a percent of the 360 s limit.

Hourly job `emit-stuck-card-lines` (#2936, part of #1728): `every: 60`, 120 s cap; it sits here because the 15-min lane budget is full.

Format, pain lines and tests: the same as user-jobs.d. Each job names itself on its line 2 (`# Clock user job (#N): ...`); `tests/test_readmes_name_their_parts.sh` mode `jobs` checks it. To list them: `CLOCK_JOBS_DIR=modules/clock/user-jobs-fast.d python3 -I modules/clock/jobs.py --list-jobs`.

Failure log (#3281, part of #1728): each detached launcher (brief-manager-pr, claude-flow, claude-route-now, deadline-tick, p0-file-cards, pain-restarts, planner-run, post-p0-action-log, run-health-checks, run-master-log-rules, secretary, summarize-held-card-topics, task-line-writer) passes `-p ExecStopPost=modules/clock/log-detached-result NAME` to systemd-run, so a failed or timed-out pass writes one `job.failed` line to the master log; recheck-refused-done gets the same from `../start-detached-job`. Every run also writes `CLOCK_STATE_DIR/NAME.last` (planner-run since #3834). Test: tests/clock/test_fast_launchers_log_failure.py.

Stopping unit (#3806): claude-flow, claude-route-now, deadline-tick, pain-restarts, run-master-log-rules, secretary and task-line-writer read the state printed by `systemctl --user is-active` and skip the tick on active, activating, deactivating (and reloading), and start the pass with `systemd-run --no-block`, so a launcher never waits on a unit that is still stopping. `is-active -q` alone is false for deactivating.

Lock held (#3734, part of #1728): when the router lock (routes.db.lock) is held, tools/route-if-run-ended prints "route-now: lock held; retry next minute", keeps STATE/route-now.json as it was, starts no router and exits 0; the next minute runs the pass.

Cut pass (#3584, part of #1728): `claude-route-now --pass` runs the router under `timeout` (ROUTE_NOW_CAP, 145 s). A pass cut at the cap (timeout exit 124) is not a failure: it exits 0 and writes one level 1 `job.cut` line ("pass cut at ROUTE_NOW_CAP=145s") to the master log; the next wake run redoes the pass. 6 such lines in 3600 s raise to level 2 (rule in modules/pain/master-log-rules/jobs.json). Any other non-zero exit still fails and logs `job.failed`.

## Phase 5 jobs (#2641)
Each is a 10 s launcher: `modules/phase5/start-clock-job` checks the switch, then starts transient unit `clock-NAME-run` capped by RuntimeMaxSec (decision 0203) as the claude-hub group, and returns. Test: tests/test_clock_job_phase5.sh.
- `phase5-builds-tick`: builds_tick.py, every 5 min, only when switch builds is shadow, 120 s cap.
- `phase5-planner-tick`: planner_tick.py, every 10 min, switch builds, 180 s cap.
- `phase5-review-tick`: review_tick.py, every 5 min, switch review, 300 s cap.
- `phase5-shadow-tick`: tools/run-phase5-shadow-tick (replies), every 5 min, switch replies, 900 s cap.
- `phase5-replies-new-tick`: tools/run-phase5-replies-new-tick, every 5 min, no shadow gate (the wrapper runs only when switch replies is new or retired), 600 s cap.
- `phase5-review-new-tick`: tools/run-phase5-review-new-tick, every 5 min, no shadow gate (the wrapper runs only when switch review is new or retired), 300 s cap.
- `phase5-export-events`: tools/phase5-export-events, every 5 min, no switch gate (the preflight needs its file before the shadow starts), 120 s cap, nice 10.

## Board follower (#2650)
Same launcher. Test: tests/test_clock_job_board-follow.sh.
- `board-follow`: modules/ingest/follow.py follow (board -> hub, one pass), every 5 min, no switch gate, 120 s cap, nice 10; REPO comes from board.env.

## Planner run (#3527)
- `planner-run`: start-planner-run --p0 1728 as a detached transient unit (flock, skipped while the last one runs, starts or stops: #3834), every minute (#3555), 10 s launcher. A start refused with "already loaded" (the old unit name not yet freed) is retried once after PLANNER_RETRY_PAUSE (1 s); any other start error ends the tick (#3877).

## Review brief (#4073)
- `brief-manager-pr`: modules/review-agent/brief-manager-pr as a detached transient unit (flock, RuntimeMaxSec 300, MemoryMax 2G; skipped while the last one runs, starts or stops), every 5 min, 10 s launcher. Was the slow lane (every cleanups run). Test: tests/test_clock_job_brief_manager_pr.sh.

Pacing (decision 0247): a job others wait on (planner, routing, review, replies) runs from the 1-min lane or on an event, never on the slow clock lane.

## P0 card notes (#3685)
- `p0-card-events`: tools/post-p0-card-events --p0 1728 as a detached transient unit (flock, skipped while the last one runs), every 15 min, 10 s launcher. The 15-min lane budget is full.

Hourly job `score-user-messages` (#4528, part of #1728): `every: 60`, 10 s launcher; the scoring runs detached under flock. It sits here because the 15-min lane budget is full (lesson 3955).

## P0 action log (#4498)
- `post-p0-action-log`: tools/log-p0-action --post as a detached transient unit (60 s cap, skipped while the last one runs), `every: 15`, 10 s launcher. In this lane because the 15-min lane budget is exactly full (a new slow job fails tests/clock/test_user_jobs_budget.py under UTC).

## File cards (#4624)
- `p0-file-cards`: `tools/route-start --file-cards` (p0_step.py file-cards: one Queued card per cardless user key) as its own transient unit (flock, RuntimeMaxSec 300; skipped while the last one runs), every 5 min, 10 s launcher. It used to be a detached child of route-start inside the router pass unit; systemd killed it with the unit's cgroup, so no card was filed (RCA 0147). Every run writes dated lines to planner-run/p0-step-file-cards.log, including each fail-open path. Test: tests/test_clock_job_p0_file_cards.sh.

## Held-card topics (#4656)
- `summarize-held-card-topics`: `every: 30`, 10 s launcher of transient unit `clock-summarize-held-card-topics-run` (RuntimeMaxSec 120; skipped while it runs). tools/extract-transcript-topics reads new transcript lines (no model call) and the summary is posted as "L4 service" on the card the manager's task line names; nothing new, no post. In this lane because the 15-min lane budget is full.

## Refused DONE ALREADY (#4685)
- `recheck-refused-done`: every minute (no manifest), started detached by `../start-detached-job` (RuntimeMaxSec 600). tools/recheck-refused-done checks the evidence of a refused DONE ALREADY row and verifies the card, or the first time sends it back to the worker; a second miss is left to the manager.

## Secretary waits (#4579)
- `journal-secretary-waits`: every minute (no manifest). tools/journal-secretary-waits journals open secretary items as manager_wait / manager_done rows (RCA 0037). A row the hub refuses (exit 1) is not a job failure; it is tried again next run.
