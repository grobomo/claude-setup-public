# Pain producers
<!-- Index: Pain producers || One line per producer: pain, when, where (#2459) -->

One read-only script per sensor input (#2307). A producer prints the input on stdout and writes no file. On any failure it exits non-zero and prints nothing, so the old input stays. Parent page: modules/pain/README.md (sensors, verify.py).

## When they run and where the output goes

- When: `tools/fill-pain-inputs` (#2295) runs each producer only when its input file is older than the max age in its `TABLE` (the same ages as `INPUT_FILES` in modules/pain/verify.py). Exception: `tool-crash`, run by the caller that saw the crash.
- Where: the writer saves stdout to `PAIN_INPUTS_DIR/NAME` (temp file + rename), then touches `PAIN_INPUTS_DIR/.heartbeat`. verify.py hands that file to the sensor as its `PAIN_*_FILE`.
- Exit codes (#3112): 1 = the source failed or has a bad shape; 3 = no source (env unset and no default in this repo), with one stderr line `no source: WHY`.
- Nothing here is live yet: Phase 5 wires the writer.

## Files

Each line: file (pain kind it feeds): source; when (max age); output file under `PAIN_INPUTS_DIR`.

- `bad-post` (bad_post): comment bodies from `gh api` issue comments, cut to the text the sensor matches; every 5 min; `bad-post` (`PAIN_COMMENTS_FILE`).
- `ci-failing` (ci_failing): `gh run list`, all workflows and branches; every 5 min; `ci-failing` (`PAIN_CI_RUNS_FILE`).
- `data-wiped-baseline` (data_wiped): file and byte counts of `PAIN_DATA_DIR`, never below the last baseline (read from `PAIN_INPUTS_DIR/data-wiped-baseline` when set, else `STATE_DIR/data-wiped-baseline.json`); every 24 h; `data-wiped-baseline` (`PAIN_BASELINE_FILE`).
- `detached-jobs` (detached_job_stale, card ND of #1728): `PAIN_JOBS_DIR` manifests (default `modules/clock/user-jobs-fast.d`) and their `NAME.last` mtimes in `PAIN_STATE_DIR` or `CLOCK_STATE_DIR` (both unset: exit 3); every 5 min; `detached-jobs` (`PAIN_DETACHED_JOBS_FILE`).
- `duplicate-post` (duplicate_post): claude replies from issue comments, body as a sha256; every 5 min; `duplicate-post` (`PAIN_POSTS_FILE`).
- `guard-refused` (guard_refused): the claim gate log `flow-claims.jsonl` in the state dir; every 5 min; `guard-refused` (`PAIN_GUARD_FILE`).
- `hook-denials` (hook_deny_repeat, card ND of #1728): the JSON file `PAIN_HOOK_DENIALS_SRC` (the Phase 4 hook counter is not built, so unset: exit 3); every 5 min; `hook-denials` (`PAIN_HOOK_DENIALS_FILE`).
- `idle-with-work` (idle_with_work): the router tick log `router-worker-ticks.jsonl`, lock-held rows skipped; prints the router's `startable` and the `queued` count (c-938); every 2 min; `idle-with-work` (`PAIN_IDLE_FILE`).
- `main-red` (main_red): `gh run list --branch main`; every 5 min; `main-red` (`PAIN_MAIN_RUNS_FILE`).
- `master-log` (master_log_health, predictor_drift; card ND of #1728): `master.jsonl.1`, `master.jsonl` and `spool.jsonl` in `MASTER_LOG_DIR` (default the tools/master-log folder; none: exit 3), as seq runs, spool size and mtime, and the first `score.merged_prs` mase per day, one object the writer splits; every 5 min; `master-log-health` (`PAIN_MASTER_LOG_HEALTH_FILE`) and `predictor-drift-scores` (`PAIN_PREDICTOR_SCORES_FILE`).
- `past-due` (past_due): `tools/deadline` list, as a hub `GET /deadlines` body; every 10 min; `past-due` (`PAIN_DEADLINES_FILE`).
- `planner-raised` (planner_raised, card 3350 of #1728): newest 200 rows of `planner-pains.jsonl` in the state dir (none: exit 3); every 5 min; `planner-raised` (`PAIN_PLANNER_PAINS_FILE`).
- `planner-starved` (planner_starved, card 3350 of #1728): workers in p0-standby with nothing startable (`router-heartbeat.json`, `p0-standby-seen.json`) and the last posted tick of `planner-ticks.jsonl` (plus `ticks`, the results of the newest 12 ticks for the yield check, #4121, and `top_refusal`, the commonest refusal reason of the newest 12 ticks, read from the `why` text) (start-planner-run's folder: `$PLANNER_STATE_DIR`, else `~/.local/state/planner-run`) (no heartbeat or no ticks: exit 3); every 5 min; `planner-starved` (`PAIN_PLANNER_FILE`).
- `session-overrun` (session_overrun): claude lines of `ps -eo pid=,etimes=,comm=`; every 2 min; `session-overrun` (`PAIN_PS_FILE`).
- `state-mismatch` (state_mismatch): board and hub task status (optional `PAIN_BOARD_CACHE` fresh cards file, #3494; if the board call fails or times out, the cache is used when at most `PAIN_BOARD_STALE_MAX_S` (600) s old, one stderr line names its age, #3562; env unset: the repo tools `tools/print-hub-tasks`, `tools/board cards-json`, `tools/list-status-block-cards`, #3157; a set variable wins; a missing default tool: exit 3, #3112), one JSON object the writer splits; every 5 min; `state-mismatch-board` (`PAIN_BOARD_FILE`) and `state-mismatch-hub-tasks` (`PAIN_HUB_TASKS_FILE`).
- `tool-crash` (tool_crash): TOOL, RC and the log tail, given as arguments; no timer, the crashed unit's caller runs it and writes the file itself (max age 2 min); `tool-crash` (`PAIN_TOOL_RESULT_FILE`).
- `unchecked-push` (unchecked_push): last 20 commits on main and their CI runs; every 5 min; `unchecked-push` (`PAIN_PUSHES_FILE`).
- `unread-attachment` (unread_attachment): `PAIN_ATTACHMENTS_CMD` output (default `tools/list-inbound-attachments`, #3141) plus the host clock (no source files: exit 3, #3112); every 5 min; `unread-attachment` (`PAIN_ATTACHMENTS_FILE`).
- `unsaved-work` (unsaved_work): handoff and last-run mtimes (default `handoff.md` and `claude-work.log` in the state dir, env `PAIN_HANDOFF_SRC`/`PAIN_LAST_RUN_SRC` win, missing default: exit 3; #3112), as one object the writer splits; every 5 min; `unsaved-work-handoff` (`PAIN_HANDOFF_FILE`) and `unsaved-work-last-run` (`PAIN_LAST_RUN_FILE`).
- `verdict-invalid` (verdict_invalid): `PAIN_VERDICTS_CMD` review verdict records, shape-checked (unset: `tools/list-review-verdicts`, #3140); every 5 min; `verdict-invalid` (`PAIN_VERDICTS_FILE`).
- `worker-pr-stale` (past_due, RCA 0032): open worker PRs from `gh pr list`; every 5 min; `worker-pr-stale` (`PAIN_PRS_FILE`).
- `worker-unsaved` (unsaved_work, RCA 0028): last 2000 lines of the router journal `claude-work.log`; every 5 min; `worker-unsaved` (`PAIN_JOURNAL_FILE`).
- `_comments.py`: not a producer. Shared filter of `bad-post` and `duplicate-post`, so full comment bodies never leave the script.
- `README.md`: this page.

Tests: tests/test_pain_producers_*.sh (gh, host, board, runs, default sources, unsaved/wiped), tests/test_fill_pain_inputs.sh, tests/test_pain_inputs_e2e.sh, tests/pain/test_sensor_inputs_nd.py (the 4 card ND producers).
