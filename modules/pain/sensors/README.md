# Pain sensors
<!-- Index: Pain sensors || One read-only check per pain kind (#2261, #2454) -->

Phase 3 of the rebuild (plan: wiki/plans/rebuild-phase-3.md). After a runbook, `../verify.py` runs the kind's sensor (named by `sensor` in `../catalog.json`) to decide whether the pain is gone: exit 0 closes the case, anything else moves it to `diagnosing`. A sensor is read-only: it reads one input file named by an env var (`PAIN_*_FILE`, filled from `PAIN_INPUTS_DIR` by verify.py), uses no network and writes nothing. Missing or bad input means exit 1 (not cleared). With `PAIN_RAISE=1` (the detector run) a sensor may also raise pain via `tools/pain-raise`. Inputs come from `../producers/`; see ../README.md for the env var and max age of each.

## Files

Each line: file, the kind it checks, what exit 0 means.

- `bad-post` (bad_post): no recent reply is a bad post.
- `canary-touched` (canary_touched): the saved canary_scan.py output is one 'no canary token' line.
- `chain-unsealed` (chain_unsealed): the pain chain is sealed (append-only flag), or unsealed under 48 h (PAIN_SEAL_FILE = rewards/seal.json from scorer/tick.py).
- `ci-failing` (ci_failing): no CI job failed on main or a PR.
- `data-wiped` (data_wiped): the data is still there.
- `detached-job-stale` (detached_job_stale): no detached clock job has a NAME.last older than 3x its manifest `every` (PAIN_DETACHED_JOBS_FILE from producers/detached-jobs; fallback PAIN_JOBS_DIR, PAIN_STATE_DIR; PAIN_TICK_MIN default 15; exit 2 names the job).
- `duplicate-post` (duplicate_post): no duplicate post.
- `guard-refused` (guard_refused): no refusal is left standing.
- `hook-deny-repeat` (hook_deny_repeat): no task is stuck on a repeated hook denial (PAIN_HOOK_DENIALS_FILE from producers/hook-denials).
- `idle-with-work` (idle_with_work): no worker slot is idle while work is queued.
- `main-red` (main_red): the newest completed run on main did not fail.
- `master-log-health` (master_log_health): master log seq has no gap and the spool is drained (PAIN_MASTER_LOG_HEALTH_FILE from producers/master-log; fallback MASTER_LOG_DIR).
- `past-due` (past_due): no pending hub deadline is past due.
- `predictor-drift` (predictor_drift): the merged-PR predictor beat the naive guess on at least one of the last `days` scored days, or under `min_scored` days are scored (PAIN_PREDICTOR_SCORES_FILE from producers/master-log; fallback MASTER_LOG_DIR; limits in catalog `predictor_drift`).
- `planner-raised` (planner_raised): the planner raised no pain in the last hour; one case per key (card 3350 of #1728).
- `planner-starved` (planner_starved): no worker sat in p0-standby with nothing startable over 30 min while the planner posted no tick, and at least 6 of the newest 12 ticks are "posted" (yield, #4121; under 12 ticks: no yield judgement); a low-yield message names the top refusal reason (cards 3350, 4129 of #1728) (card 3350 of #1728).
- `producer-heartbeat` (producer_stale): the inputs writer touched its heartbeat recently (exit 2 = too old).
- `resource-oom` (resource_oom): the host has enough free memory.
- `session-overrun` (session_overrun): no claude process is older than the limit.
- `state-mismatch` (state_mismatch): the board matches the hub.
- `tool-crash` (tool_crash): the last run of a router or dispatch tool did not crash.
- `unchecked-push` (unchecked_push): every push was checked.
- `unread-attachment` (unread_attachment): no attachment is unread.
- `unsaved-work` (unsaved_work): the handoff file exists and is newer than the last run.
- `verdict-invalid` (verdict_invalid): reviews are sound.
- `worker-pr-stale` (past_due): no non-draft worker PR is open too long.
- `worker-unsaved` (worker_unsaved): no worker stop note without saved work.
- `README.md`: this page (the pairing test skips it).

## Add a sensor

1. Name it with lowercase letters, digits and hyphens only: verify.py runs only `^[a-z0-9-]+$`.
2. Copy a sensor (for example `main-red`): read the input from a `PAIN_*_FILE` env var, exit 0 when the pain is gone, 1 on pain or bad input. Make it executable.
3. Set the kind's `sensor` in `../catalog.json`. `tests/pain/test_sensor_pairing.py` fails for a file no kind names.
4. If it needs a new input, add a producer in `../producers/`, its row in `INPUT_FILES` in verify.py and in `TABLE` in tools/fill-pain-inputs (same max age). A sensor with no producer file goes on `NO_INPUT` in verify.py with a reason; `tests/pain/test_sensor_inputs_nd.py` fails for a sensor on neither (card ND of #1728).
5. Add a test to `tests/pain/test_sensors.py`.

## First steps

Run the sensor tests from the repo root:

```
cd tests/pain
```

then:

```
python3 -I test_sensors.py
python3 -I test_sensor_pairing.py
```

Expected: each ends with `OK`.
