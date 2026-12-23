# Pain: catalog and case table
<!-- Index: Pain catalog, case table and runbooks || Phase 3 steps 1 and 4 (#1763, #1785) -->

Phase 3 of the rebuild (plan: wiki/plans/rebuild-phase-3.md). Step 1 (#1763) adds the data only. Nothing here runs yet and nothing is in live settings: Phase 5 wires it.

## Files

- `catalog.json`: the one place that says what a pain `kind` means: `owner` (a role), `runbook`, `sensor` (null until step 4), `settle_s`, `deadline_min`, `severity` (1-3), `groupable`. The `rcas` table maps every wiki/rca page to a kind, with `fixes_cause` (y/n): "n" means the runbook would only hide the symptom, so that kind uses `diagnose-only`. A kind not in the catalog gets `unknown_kind` (owner manager, diagnose-only). `storm` holds the storm threshold (5 cases in 10 min).
- `runbooks/`: one script per runbook name (#1785), each a thin wrapper for `runbook.py`. All are idempotent (tests run each twice). They only add hub tasks with an Idempotency-Key, write flag files under `PAIN_CTL_DIR` (`merges.frozen`, `slots`, `resync/`, `handoff/`: Phase 5 wires the readers), or (`restart-unit`) write a request file `restart/UNIT.req` for a validated unit name. The responder never calls systemctl: its dynamic user has no user manager (#2156). `apply_restarts.py`, run by a user timer of the main user (drafts `pain-restarts.service.draft`, `pain-restarts.timer.draft`, not installed), does `systemctl --user try-restart` for each valid, newer request, with no root. `restore-handoff` copies the newest journal entry of type `handoff` back to a file (exit 4 if none). Nothing is in live settings.
- `allowlist.txt`: the runbook names the responder may run; any other name is refused (case to `diagnosing`, signal `runbook_denied` to the self-pain spool).
- `verify.py`: after a runbook the case is `verifying`; the kind's `sensor` (an executable in `PAIN_SENSOR_DIR`, exit 0 = pain gone) decides: cleared closes the case, anything else moves it to `diagnosing`. The runbook's exit code is ignored. A kind with `sensor` null stays in `verifying` (sensors: see below). With `PAIN_INPUTS_DIR` set (#2300), verify.py sets each sensor's `PAIN_*_FILE` to `INPUTS/<name>` and `PAIN_MEMINFO_FILE`, and refuses (not cleared, sensor not run) a file that is missing, older than its max age (`INPUT_FILES` in verify.py, same table as the plan) or dated in the future.
- Signal and case fields: hub contract v2 (modules/hub/contract/hub-api.json, types Pain and Case). The hub keeps at most one non-closed case per fingerprint: a repeat signal merges (`signal_count`, `subjects`, `last_ts`) and emits `case.merged`. A signal with no fingerprint always opens a new case (v1 callers keep working).

## Changes from the plan's first mapping

Checked against each RCA page's cause chain. Runbooks that would not fix the cause now go to `diagnose-only`: 0001 `cursor_stuck` (the mark is wrong in code; a restart keeps it), 0010 `store_locked` (a long write lock in code), 0018 and 0020 `tool_crash` (code bugs: argv size, empty field), 0025 `unread_attachment` (a retry still gets only the link), 0031 `resource_oom` (fewer slots do not stop a shim loop). `past_due` (0029, 0032) has owner merger: both are worker PRs.

## Adding an RCA

A new wiki/rca page needs a row in `catalog.json` `rcas`, in tests/pain/rca-signals.json, and in the owner list of tests/pain/test_catalog.py, or the test fails.

Tests: `python3 -I tests/pain/test_catalog.py`, `python3 -I tests/pain/test_runbooks.py`.

## Responder core (#1779, step 3)

`responder.py`: a hub client, plain code. For a case in `open` it claims the case (a hub task `pain.case` and its lease), sets owner, runbook and deadline from the catalog and state `runbook` in one compare-and-set (`POST /cases/{id}/state`, contract v3), runs the runbook, then sets `verifying` (the sensor check is step 4). Repeats merge in the hub, so the responder skips a case already past `open`. A responder killed mid-runbook leaves its lease; when it expires the next responder resumes the case in `runbook` (runbooks are idempotent). Heartbeat: a leased task `pain.responder.heartbeat` per name; `stale_responders()` lists expired ones. Cases from `pain.responder` itself are never handled. Test: `python3 -I tests/pain/test_responder.py`.

## Flood, storm, RCA card (#1794, step 6)

`storm.py` runs before a signal goes to `POST /pain`: same fingerprint merges (the hub); a `groupable` kind joins an open case of the same kind, owner and source family by taking that case's fingerprint; more than `storm.threshold` cases of one family in `storm.window_min` minutes send the next signals to one `storm` case. `inhibited()` mutes escalation (a user message) for every case while a `hub_down` case is open, and for a storm's cases while it is open; `diagnose.process(mute=storm.mute_fn(...))` returns `muted` and leaves the case in `diagnosing`. `rca_card.py`: 3 cases of one fingerprint in 7 days make one `rca.request` message to the hub; dry run unless `PAIN_RCA_CARD=1` (then `gh issue create` in `PAIN_RCA_REPO`). Nothing calls these live yet: Phase 5 wires them. Tests: `python3 -I tests/pain/test_flood.py`, `python3 -I tests/pain/test_rca_card.py`.

## Sensors (#2261)

`sensors/`: one read-only executable per kind, exit 0 = pain gone, 1 = still there or input missing. Names use hyphens: `verify.py` only runs `^[a-z0-9-]+$`. Each reads state from a path in an env var (the caller fills it; no network, no writes):
- `past-due` (past_due): `PAIN_DEADLINES_FILE`, a hub `GET /deadlines` body; pain = a `pending` deadline with `due_at` before now.
- `resource-oom` (resource_oom, RCA 0031): `PAIN_MEMINFO_FILE`, /proc/meminfo format; pain = MemAvailable under `PAIN_MEM_MIN_PCT` (default 8) of MemTotal.
- `worker-pr-stale` (past_due, RCA 0032): `PAIN_PRS_FILE`, `gh pr list --json number,createdAt,isDraft,labels` output; pain = a non-draft PR open over `PAIN_PR_LIMIT_H` (default 4) hours.
- `unsaved-work` (unsaved_work): `PAIN_HANDOFF_FILE` and `PAIN_LAST_RUN_FILE`; cleared = the handoff exists and its mtime is newer than the last-run marker.
- `session-overrun` (session_overrun): `PAIN_PS_FILE`, lines of `ps -eo pid=,etimes=,comm=`; pain = a `claude` process older than `PAIN_SESSION_MAX_MIN` (default 60).
- `producer-heartbeat` (producer_stale, #2301): `PAIN_HEARTBEAT_FILE`, the stamp tools/fill-pain-inputs touches; exit 0 = mtime within `PAIN_HEARTBEAT_MAX_MIN` (default 10) minutes, 2 = older (pain), 1 = file missing or bad setting.
Other kinds keep `sensor` null. Who writes those input files is Phase 5 wiring. Test: `python3 -I tests/pain/test_sensors.py`.

## Producers and inputs (#2307)

`producers/`: one read-only script per input. It prints the input on stdout and writes no file. `tools/fill-pain-inputs` (the writer, #2295) runs a producer when its input is stale and saves the output to `PAIN_INPUTS_DIR/NAME` (temp file + rename), then touches `.heartbeat`. `verify.py` refuses an input older than the max age. Checked against `INPUT_FILES` in verify.py and the scripts, not copied from the plan. `_comments.py` is a helper of bad-post and duplicate-post, not a producer.

Each row: producer (sensor, file under INPUTS), env var, max age.

```
ci-failing        5m
  PAIN_CI_RUNS_FILE
main-red          5m
  PAIN_MAIN_RUNS_FILE
bad-post          5m
  PAIN_COMMENTS_FILE
duplicate-post    5m
  PAIN_POSTS_FILE
unchecked-push    5m
  PAIN_PUSHES_FILE
worker-pr-stale   5m
  PAIN_PRS_FILE
past-due          10m
  PAIN_DEADLINES_FILE
state-mismatch    5m
  PAIN_BOARD_FILE
  PAIN_HUB_TASKS_FILE
unread-attachment 5m
  PAIN_ATTACHMENTS_FILE
verdict-invalid   5m
  PAIN_VERDICTS_FILE
idle-with-work    2m
  PAIN_IDLE_FILE
session-overrun   2m
  PAIN_PS_FILE
guard-refused     5m
  PAIN_GUARD_FILE
unsaved-work      5m
  PAIN_HANDOFF_FILE
  PAIN_LAST_RUN_FILE
worker-unsaved    5m
  PAIN_JOURNAL_FILE
tool-crash        2m
  PAIN_TOOL_RESULT_FILE
data-wiped-baseline 24h
  PAIN_BASELINE_FILE
```

- `state-mismatch` and `unsaved-work` feed two files each. Their rows in the writer's TABLE name the producer and a JSON key (`state-mismatch-board` = `state-mismatch` key `board`, and so on), each file keeps its own stale check. A value with `age` gets the file mtime now-age, so only the handoff/last-run order survives (verify.py refuses an old file).
- `tool-crash` has no row in the writer's TABLE: it needs the crashed unit's tool, exit code and log (`tool-crash TOOL RC [LOGFILE]`), so that unit's wrapper runs it and writes `tool-crash` in the inputs dir (max age 2m).
- Default sources (env vars the writer's caller sets): `state-mismatch` reads `PAIN_HUB_TASKS_CMD`, `PAIN_BOARD_CMD`, `PAIN_STATUS_BLOCKS_CMD`, optional `PAIN_TASK_LINE_CMD`; `unsaved-work` reads `PAIN_HANDOFF_SRC` and `PAIN_LAST_RUN_SRC` (or two args). The other producers' sources are in each script's header.
- `heartbeat`: no producer. The writer itself touches `.heartbeat` (`PAIN_HEARTBEAT_FILE`, sensor `producer-heartbeat`, 10 min).
- `resource-oom` needs no producer: it reads /proc/meminfo.
- Settings (`PAIN_*_MIN`, `_PCT`, `_H`) are not inputs.
