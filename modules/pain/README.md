# Pain: catalog and case table
<!-- Index: Pain catalog, case table and runbooks || Phase 3 steps 1 and 4 (#1763, #1785) -->

Phase 3 of the rebuild (plan: wiki/plans/rebuild-phase-3.md). Step 1 (#1763) adds the data only. Nothing here runs yet and nothing is in live settings: Phase 5 wires it.

## First steps

Nothing here is live yet. The dirs, drop-in and responder installers run as root, in a gsu plan (a manager step). The drop-in and responder installers take `--undo`; the dirs installer takes the main user's name (`USER`) and has no undo. The restarts timer installs as the main user, with no root:

1. Check the data and the runbooks: `python3 -I tests/pain/test_catalog.py` and `python3 -I tests/pain/test_runbooks.py`.
2. Create the inputs directories: `sh modules/pain/install-pain-inputs-dirs.sh USER` (USER is the main user).
3. Install the inputs drop-in: `sh modules/pain/install-pain-inputs-dropin.sh`.
4. Install the responder unit: `sh modules/pain/install-pain-responder.sh`.
5. Install the restarts timer (a user timer): `sh modules/pain/install-pain-restarts-timer.sh`.
6. Check: `systemctl status pain-responder` shows the unit, and `systemctl --user list-timers` shows `pain-restarts`.

## Files

- `catalog.json`: the one place that says what a pain `kind` means: `owner` (a role), `runbook`, `sensor` (null until step 4), `settle_s`, `deadline_min`, `severity` (1-3), `groupable`. The `rcas` table (no longer in this file: `rcas_loader.catalog()` fills it from `rcas.d/`, #4480) maps every wiki/rca page to a kind, with `fixes_cause` (y/n): "n" means the runbook would only hide the symptom, so that kind uses `diagnose-only`. A kind not in the catalog gets `unknown_kind` (owner manager, diagnose-only). `storm` holds the storm threshold (5 cases in 10 min).
- `rcas.d/`: one `NNNN.json` per wiki/rca page: its catalog row, signal, expected case and owner (#4480). Add one file per RCA; never put the row back in `catalog.json`.
- `rcas_loader.py`: merges `rcas.d/` into the old maps (`catalog_rcas`, `signals`, `owners`, `catalog`). Every reader uses it.
- `runbooks/`: one script per runbook name (#1785), each a thin wrapper for `runbook.py`. All are idempotent (tests run each twice). They only add hub tasks with an Idempotency-Key, write flag files under `PAIN_CTL_DIR` (`merges.frozen`, `slots`, `resync/`, `handoff/`: Phase 5 wires the readers), or (`restart-unit`) write a request file `restart/UNIT.req` for a validated unit name. The responder never calls systemctl: its dynamic user has no user manager (#2156). `apply_restarts.py`, run by a user timer of the main user (drafts `pain-restarts.service.draft`, `pain-restarts.timer.draft`, not installed), does `systemctl --user try-restart` for each valid, newer request, with no root. `restore-handoff` copies the newest journal entry of type `handoff` back to a file (exit 4 if none). Nothing is in live settings.
- `adapt_limit.py`: moves the limit of a noise kind only inside its `limit_bounds` row in `catalog.json` (#3150); one master-log line `adapt.limit` per move. A safety kind, a kind without bounds, a value past a bound, a `--from` past a bound, or `--from` equal to `--to` is refused (exit 2, nothing logged). Test: `python3 -I tests/pain/test_adapt_limit.py`.
- `heldout/`: replays held-out scenarios against the sensors and prints only counts (#3182); see `heldout/README.md`. Test: `python3 -I tests/pain/test_replay_heldout.py`.
- `producers/`: one read-only script per sensor input; see the Producers section below and `producers/README.md`.
- `scorer/pain-canary.rules`: draft auditd rules for the canary decoy, not installed (#3196); see `scorer/README.md`.
- `sensors/`: one read-only check per pain kind (exit 0 = pain gone); see the Sensors section below and `sensors/README.md`.
- `detect-manager-wait`: the manager-wait meter (#4067, RCA 0037). Reads `manager_wait`/`manager_done` rows of the phase5 events file; an idle worker (`PAIN_IDLE_FILE`) plus an oldest open wait over `MANAGER_WAIT_MIN` (default 30) min gives one `idle_with_work` signal; each wait over `MANAGER_WAIT_LONG_MIN` (default 120) gives its own. `PAIN_RAISE=1` raises them. Test: `bash tests/test_manager_wait.sh`.
- `README.md`: this page.
- `master_log_rules.py`: the master-log rules layer (#2893, plan wiki/plans/master-log.md Phase B). A pure library: an event in the plan's line format gives a level 0-4 and an action (drop, note, pain-low, pain-high, pain-critical, or repeat). Only a rule sets level 3-4; no rule caps at 1; `origin=masterlog` caps at 1 and never raises; one fingerprint within 10 min collapses into one repeat count (`flush()`). Levels 2-4 call `tools/pain-raise` (severity 1-3); it never opens cards. It does not touch the log file (the writer is `tools/master-log`).
- `master-log-rules/`: one starter rules file per part (`jobs.json`, `cards.json`, `resources.json`, `alarms.json`, `hub.json`, `guard.json`, `leak.json`, `review-agent.json`): kind pattern -> level, optional count threshold in a window, optional `expected` flag.
- `apply-master-log-rules`: runs the rules layer on the real master log (#2931). Reads lines with seq above its cursor (`rules-runner.seq` in the master-log state dir) from `master.jsonl.1` and `master.jsonl`, skips `origin=masterlog`, raises levels 2-4 via `tools/pain-raise`, prints the repeat lines and a summary as JSON. `MASTER_LOG_OFF=1` or `--dry-run`: raises nothing, cursor still moves. Runs every 5 min as the clock job `modules/clock/user-jobs-fast.d/run-master-log-rules` (#2946). Test: `python3 -I modules/pain/tests/test_apply_master_log_rules.py`.
- `tests/test_master_log_rules.py`: fixtures for the 5 parts, the 100-failure flood, the feedback guard. Run: `python3 -I modules/pain/tests/test_master_log_rules.py`.
- `tests/test_apply_master_log_rules.py`: runner tests (cursor, origin skip, kill switch, flood repeat lines). Run: `python3 -I modules/pain/tests/test_apply_master_log_rules.py`.
- `producers/README.md`: one line per producer: the pain it feeds, when it runs, where its output goes (#2459).
- `allowlist.txt`: the runbook names the responder may run; any other name is refused (case to `diagnosing`, signal `runbook_denied` to the self-pain spool).
- `verify.py`: after a runbook the case is `verifying`; the kind's `sensor` (an executable in `PAIN_SENSOR_DIR`, exit 0 = pain gone) decides: cleared closes the case, anything else moves it to `diagnosing`. The runbook's exit code is ignored. A kind with `sensor` null (or not in the catalog) stays in `verifying` until it is quiet: the next responder scan closes it once `last_ts` (else `opened_at`) is older than `PAIN_QUIET_CLOSE_S` (default 1800 s, #3510); a repeat moves `last_ts`. A kind with a sensor is never closed this way (sensors: see below). With `PAIN_INPUTS_DIR` set (#2300), verify.py sets each sensor's `PAIN_*_FILE` to `INPUTS/<name>` and `PAIN_MEMINFO_FILE`, and refuses (not cleared, sensor not run) a file that is missing, older than its max age (`INPUT_FILES` in verify.py, same table as the plan) or dated in the future.
- Signal and case fields: hub contract v2 (modules/hub/contract/hub-api.json, types Pain and Case). The hub keeps at most one non-closed case per fingerprint: a repeat signal merges (`signal_count`, `subjects`, `last_ts`) and emits `case.merged`. A signal with no fingerprint always opens a new case (v1 callers keep working).

## Changes from the plan's first mapping

Checked against each RCA page's cause chain. Runbooks that would not fix the cause now go to `diagnose-only`: 0001 `cursor_stuck` (the mark is wrong in code; a restart keeps it), 0010 `store_locked` (a long write lock in code), 0018 and 0020 `tool_crash` (code bugs: argv size, empty field), 0025 `unread_attachment` (a retry still gets only the link), 0031 `resource_oom` (fewer slots do not stop a shim loop). `past_due` (0029, 0032) has owner merger: both are worker PRs.

## Adding an RCA

A new wiki/rca page needs one file `modules/pain/rcas.d/NNNN.json` with its catalog row (`catalog`), `signal`, `expect` and `owner`, or the test fails. `rcas_loader.py` merges the directory; the three old maps (catalog `rcas`, rca-signals.json, OWNERS) are gone, so RCA PRs no longer conflict (#4480). `tools/split-pain-rcas` made the move.

Tests: `python3 -I tests/pain/test_catalog.py`, `python3 -I tests/pain/test_runbooks.py`.

## Responder core (#1779, step 3)

`responder.py`: a hub client, plain code. For a case in `open` it claims the case (a hub task `pain.case` and its lease), sets owner, runbook and deadline from the catalog and state `runbook` in one compare-and-set (`POST /cases/{id}/state`, contract v3), runs the runbook, then sets `verifying` (the sensor check is step 4). Repeats merge in the hub, so the responder skips a case already past `open`. A responder killed mid-runbook leaves its lease; when it expires the next responder resumes the case in `runbook` (runbooks are idempotent). Heartbeat: a leased task `pain.responder.heartbeat` per name; `stale_responders()` lists expired ones. Cases from `pain.responder` itself are never handled. Test: `python3 -I tests/pain/test_responder.py`.

## Flood, storm, RCA card (#1794, step 6)

`storm.py` runs before a signal goes to `POST /pain`: same fingerprint merges (the hub); a `groupable` kind joins an open case of the same kind, owner and source family by taking that case's fingerprint; more than `storm.threshold` cases of one family in `storm.window_min` minutes send the next signals to one `storm` case. `inhibited()` mutes escalation (a user message) for every case while a `hub_down` case is open, and for a storm's cases while it is open; `diagnose.process(mute=storm.mute_fn(...))` returns `muted` and leaves the case in `diagnosing`. `rca_card.py`: 3 cases of one fingerprint in 7 days make one `rca.request` message to the hub; a request is live (a `board add` card) only for the kinds in `PAIN_RCA_LIVE_KINDS` (default `idle_with_work`, #3675) or all kinds with `PAIN_RCA_CARD=1`; other kinds stay dry run. Nothing calls these live yet: Phase 5 wires them. Tests: `python3 -I tests/pain/test_flood.py`, `python3 -I tests/pain/test_rca_card.py`.

## Sensors (#2261)

`sensors/`: one read-only executable per kind, exit 0 = pain gone, 1 = still there or input missing. Names use hyphens: `verify.py` only runs `^[a-z0-9-]+$`. Each reads state from a path in an env var (the caller fills it; no network, no writes):
- `past-due` (past_due): `PAIN_DEADLINES_FILE`, a hub `GET /deadlines` body; pain = a `pending` deadline with `due_at` before now.
- `resource-oom` (resource_oom, RCA 0031): `PAIN_MEMINFO_FILE`, /proc/meminfo format; pain = MemAvailable under `PAIN_MEM_MIN_PCT` (default 8) of MemTotal.
- `worker-pr-stale` (past_due, RCA 0032): `PAIN_PRS_FILE`, `gh pr list --json number,createdAt,isDraft,labels` output; pain = a non-draft PR open over `PAIN_PR_LIMIT_H` (default 4) hours.
- `unsaved-work` (unsaved_work): `PAIN_HANDOFF_FILE` and `PAIN_LAST_RUN_FILE`; cleared = the handoff exists and its mtime is newer than the last-run marker.
- `session-overrun` (session_overrun): `PAIN_PS_FILE`, lines of `ps -eo pid=,etimes=,comm=`; pain = a `claude` process older than `PAIN_SESSION_MAX_MIN` (default 60).
- `detached-job-stale` (detached_job_stale, #3311): `PAIN_JOBS_DIR` (NAME.json manifests), `PAIN_STATE_DIR` (NAME.last files), `PAIN_TICK_MIN` (default 15); exit 2 and the job name when a NAME.last is older than 3 times its `every` ticks; a job with no NAME.last is skipped.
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
planner-starved   5m
  PAIN_PLANNER_FILE
planner-raised    5m
  PAIN_PLANNER_PAINS_FILE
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
master-log        5m
  PAIN_MASTER_LOG_HEALTH_FILE
  PAIN_PREDICTOR_SCORES_FILE
detached-jobs     5m
  PAIN_DETACHED_JOBS_FILE
hook-denials      5m
  PAIN_HOOK_DENIALS_FILE
```

- `state-mismatch` and `unsaved-work` feed two files each. Their rows in the writer's TABLE name the producer and a JSON key (`state-mismatch-board` = `state-mismatch` key `board`, and so on), each file keeps its own stale check. A value with `age` gets the file mtime now-age, so only the handoff/last-run order survives (verify.py refuses an old file).
- `tool-crash` has no row in the writer's TABLE: it needs the crashed unit's tool, exit code and log (`tool-crash TOOL RC [LOGFILE]`), so that unit's wrapper runs it and writes `tool-crash` in the inputs dir (max age 2m).
- Default sources (env vars the writer's caller sets): `state-mismatch` reads `PAIN_HUB_TASKS_CMD`, `PAIN_BOARD_CMD`, `PAIN_STATUS_BLOCKS_CMD`, optional `PAIN_TASK_LINE_CMD` (repo commands: `tools/print-hub-tasks`, `tools/board cards-json`, `tools/list-status-block-cards`, #3139); `unsaved-work` reads `PAIN_HANDOFF_SRC` and `PAIN_LAST_RUN_SRC` (or two args), else `handoff.md` and `claude-work.log` in the state dir; `verdict-invalid` reads `tools/list-review-verdicts` (#3140); `unread-attachment` runs `tools/list-inbound-attachments` (state-dir JSON-lines files, #3141); an unset source with no default exits 3 (#3112). The other producers' sources are in each script's header.
- `heartbeat`: no producer. The writer itself touches `.heartbeat` (`PAIN_HEARTBEAT_FILE`, sensor `producer-heartbeat`, 10 min).
- `resource-oom` needs no producer: it reads /proc/meminfo.
- Readings (#3054): `tools/write-pain-readings` stores one JSON file per sensor in `PAIN_REWARDS_DIR` (default `$XDG_STATE_HOME`, else `~/.local/state`, plus `/claude-setup/pain-readings`, mode 0700, decision 0227; never the responder state dir) through `rewards.py`: sensor, value, limit, margin, unit, checked_at. Margin is signed room left: value - limit for a floor sensor (positive = healthy), limit - value for a ceiling sensor. Readings: `resource-oom` (MemAvailable percent of MemTotal against `PAIN_MEM_MIN_PCT`, e.g. 35 vs 8 = margin 27), `session-overrun` (oldest `claude` process in minutes against `PAIN_SESSION_MAX_MIN`), `worker-pr-stale` (oldest non-draft PR in `PAIN_PRS_FILE`, in hours, against `PAIN_PR_LIMIT_H`; no PRs = 0, #3085). A bad input skips only that reading. The draft restarts unit runs it after the detectors. Tests: `tests/pain/test_pain_readings_*.py`.
- Settings (`PAIN_*_MIN`, `_PCT`, `_H`) are not inputs.

## Parts index (#2390)

One line per tracked file. tests/test_readmes_name_their_parts.sh fails if one is missing here.

Top level:
- `catalog.json`: pain kinds, owners, runbooks, sensors (the RCA table is in `rcas.d/`, #4480).
- `master_log_rules.py`: master-log rules layer (level 0-4, action, de-dupe).
- `apply-master-log-rules`: master-log rules runner (cursor, pain-raise, kill switch).
- `master-log-rules/jobs.json`: starter rules for the jobs part.
- `master-log-rules/cards.json`: starter rules for the cards part.
- `master-log-rules/resources.json`: starter rules for the resources part.
- `master-log-rules/alarms.json`: starter rules for the alarms part.
- `master-log-rules/hub.json`: starter rules for the hub part.
- `master-log-rules/guard.json`: security guard findings (level 2) and a findings-chain break (level 3), #2910.
- `master-log-rules/tokens.json`, `master-log-rules/security-digest.json`: token.expiring 2, token.unknown 1; digest.failed 2, digest.posted 0 (#2988). Test: `tests/test_master_log_rules_tokens_digest.sh`.
- `master-log-rules/leak.json`: leak scan findings (level 2, subject = repo) and a failed scan (level 3), #2924.
- `master-log-rules/review-agent.json`: a failed brief (level 2, subject = PR number) and a posted brief (level 1), #2971.
- `master-log-rules/maintenance.json`: maintenance.failed 2 (#2996).
- `master-log-rules/hardening.json`: ssh and selinux changes, level 1 (#2996).
- `master-log-rules/cloud-cert.json`: cert.check-failed 2, cert.expiring 2 (#2996). Test: `tests/test_master_log_rules_maint_hardening_cert.sh`.
- `master-log-rules/repo-fingerprints.json`, `master-log-rules/social-secretary.json`: check.failed and repo.mismatch 2, check.done 1; social-secretary.failed 2, built 1 (#2995). Test: `tests/test_master_log_rules_repo_social.sh`.
- `master-log-rules/l1-support.json`: l1-support.triaged 1, l1-support.failed 2 (#2997).
- `master-log-rules/ingest.json`: ingest.done 1, ingest.failed and ingest.verify_mismatch 2 (#2997).
- `master-log-rules/totp.json`: totp.approved 1, totp.refused and totp.failed 2 (#2997).
- `master-log-rules/private-ca.json`: ca.renewed 1, ca.renew-failed 2 (#2997).
- `master-log-rules/agent-firewall.json`: agent-firewall.denied 2 (#2997). Test for all five: `tests/test_master_log_rules_l1_ingest_totp_ca_fw.sh`.
- `master-log-rules/vps-builder.json`, `master-log-rules/wiki-viewer.json`: vps-builder.failed 2, vps-builder.applied 1; wiki-viewer.failed 2, wiki-viewer.rendered 1 (#2994). Test: `tests/test_master_log_rules_vps_wiki.sh`.
- `master-log-rules/pain.json`: good.case.closed 1, written by verify.py when the hub accepts a sensor close; a repeat close (409) writes none (#3091). Test: `tests/pain/test_verify_good_event.py`.
- `tests/`: unit tests of the pain code (`tests/test_master_log_rules.py`).
- `allowlist.txt`: runbook names the responder may run.
- `responder.py`: hub client that claims a case and runs its runbook.
- `runbook.py`: shared code of the runbook wrappers.
- `verify.py`: runs the kind's sensor after a runbook.
- `diagnose.py`: handles a case that needs diagnosis (muting, escalation); the clock user job `modules/clock/user-jobs.d/pain-diagnose` runs it for the oldest `diagnosing` case (at most 4 runs a day, a transient unit, `claude -p` with Read,Grep,Glob only; #3629).
- `fingerprint.py`: builds the fingerprint that merges repeat signals.
- `spool.py`: the signal spool (self-pain and outbox).
- `rewards.py`: store of sensor readings with a signed margin (#3054).
- `holt.py`: Holt expected-level function, pure, no store (#3086). Test: `tests/pain/test_holt.py`.
- `predict.py`: writes one `predict.merged_prs` master-log line a day (#3102): `python3 -I modules/pain/predict.py --signal merged_prs --series FILE --day YYYY-MM-DD`. FILE is a JSON list of `{day, actual}`; days before `--day` are replayed through `holt.py` and `surprise.spread_update`, no state file; a missing day is absent, not zero. Floor and spread bounds come from `predict` in `catalog.json`; no floor: exit 2, no line. Writes level 1; the `pain.json` rule gives the kind level 0 (master-log drops a level 0 add, #2977). Test: `python3 -I tests/pain/test_pain_predict.py`.
- `below_floor.py`: days in a row a signal sat at or under its `predict` floor, for the report (#3154): `python3 -I modules/pain/below_floor.py --signal merged_prs --series FILE --day YYYY-MM-DD` prints `below floor for N days`. A day above the floor resets the count; a missing day is not counted and stops it; no floor: exit 2. Test: `python3 -I tests/pain/test_below_floor.py`.
- `outbox_intake.py`: reads signals from the outbox into the pipeline.
- `notify_gate.py`: gate before a user message is sent.
- `storm.py`: flood and storm grouping before a signal is posted.
- `rca_card.py`: asks for an RCA card after 3 cases of one fingerprint.
- `apply_restarts.py`: applies `restart/UNIT.req` files with `systemctl --user try-restart`.
- `pain-responder-config-exit.conf`: systemd drop-in for the responder config exit.
- `pain-responder-inputs.conf`: systemd drop-in that sets `PAIN_INPUTS_DIR`.
- `pain-responder.service.draft`: draft unit of the responder (not installed).
- `pain-restarts.service.draft`: draft unit that runs `apply_restarts.py` (not installed).
- `pain-restarts.timer.draft`: draft user timer for that unit (not installed).
- `install-pain-inputs-dirs.sh`: creates the inputs directories.
- `install-pain-inputs-dropin.sh`: installs the inputs drop-in.
- `install-pain-responder.sh`: installs the responder unit.
- `install-pain-scorer.sh`: root-only copy of the scorer drafts into /etc (#3107).
- `enable-pain-scorer.sh`: root; exit 2 without the R3 token (/etc/credstore/pain-scorer-github); writes /etc/pain-scorer/env (REPO from PLANUSER board.env); daemon-reload, then `enable --now pain-scorer.timer`. Run `install-pain-scorer.sh` first (#3635). Queue steps: `wiki/queue/3646.steps` (#3646). Test: `python3 -I tests/pain/test_enable_pain_scorer.py`.
- `scorer/install-scorer-token.sh`: root; reads a read-only `github_pat_` token on stdin into /etc/credstore/pain-scorer-github (0600) (#3703). Test: `bash tests/pain/test_install_scorer_token.sh`.
- `install-pain-canary.sh`: root plant of the canary token, decoy and audit rules (#3213).
- `install-pain-chain-seal.sh`: root chattr seal of the chain: +a on the dir and active segment, +i on full ones; `--dry-run` prints the commands (#3240).
- `install-pain-restarts-timer.sh`: installs the restarts timer.

Runbooks (`runbooks/NAME`, wrappers of `runbook.py`):
- `runbooks/README.md`: the runbook contract (idempotent, no systemctl, exit code ignored).
- `runbooks/diagnose-only`: only records the case for diagnosis.
- `runbooks/freeze-merges`: writes the `merges.frozen` flag.
- `runbooks/requeue-review`: adds a hub task to review again.
- `runbooks/restart-unit`: writes a restart request for a unit.
- `runbooks/restore-handoff`: copies the newest handoff entry back to a file.
- `runbooks/resync-from-hub`: writes a resync request.
- `runbooks/retry-task`: adds a hub task to retry the work.
- `runbooks/slow-down`: lowers the slots flag.
- `runbooks/route-now`: writes route-now.req in PAIN_ROUTE_DIR (one router pass by tools/route-if-run-ended) and returns at once; the sensor re-check decides (#3833).

Producers (`producers/NAME`, see the section above): `producers/_comments.py` is a helper; the rest print one input each.
- `producers/_comments.py`: shared comment reader of bad-post and duplicate-post.
- `producers/bad-post`: comments that break the posting rules.
- `producers/ci-failing`: failing CI runs.
- `producers/data-wiped-baseline`: baseline of data sizes.
- `producers/duplicate-post`: repeated posts.
- `producers/detached-jobs`: clock job manifests and their NAME.last times.
- `producers/guard-refused`: refusals by a guard.
- `producers/hook-denials`: repeated hook denials per task.
- `producers/idle-with-work`: idle worker with queued work.
- `producers/main-red`: red CI runs on main.
- `producers/master-log`: master log seq runs, spool and merged-PR scores.
- `producers/past-due`: hub deadlines.
- `producers/planner-raised`: planner pain rows.
- `producers/planner-starved`: workers waiting in p0-standby and the last planner post.
- `producers/session-overrun`: process list of `claude` sessions.
- `producers/state-mismatch`: board against hub tasks.
- `producers/tool-crash`: a crashed tool, its exit code and log.
- `producers/unchecked-push`: pushes without a check.
- `producers/unread-attachment`: attachments not read.
- `producers/unsaved-work`: handoff and last-run files.
- `producers/verdict-invalid`: invalid review verdicts.
- `producers/worker-pr-stale`: stale worker PRs.
- `producers/worker-unsaved`: worker journal without saved work.

Sensors (`sensors/NAME`, exit 0 = pain gone; the first six are described above):
- `sensors/README.md`: the sensor contract (read-only, one input file, exit 0 = pain gone).
- `sensors/detached-job-stale`: no detached clock job has a NAME.last older than 3x its manifest every (#3311).
- `sensors/chain-unsealed`: the pain chain is sealed, or unsealed under 48 h (reads PAIN_SEAL_FILE = rewards/seal.json from `scorer/tick.py`).
- `sensors/bad-post`: no bad post left.
- `sensors/ci-failing`: no failing CI run.
- `sensors/data-wiped`: data is not wiped against the baseline.
- `sensors/duplicate-post`: no duplicate post.
- `sensors/guard-refused`: no recent guard refusal.
- `sensors/hook-deny-repeat`: no repeated hook denial.
- `sensors/idle-with-work`: no idle worker with work queued.
- `sensors/canary-touched`: the saved canary scan found no token.
- `sensors/main-red`: main is green.
- `sensors/master-log-health`: the master log has no seq gap and no stuck spool.
- `sensors/past-due`: no pending deadline past due.
- `sensors/planner-raised`: the planner raised no pain lately (one case per key).
- `sensors/planner-starved`: no worker starved in p0-standby while the planner stayed silent, and at least half of the newest 12 planner ticks posted (#4121).
- `sensors/producer-heartbeat`: the inputs writer is alive.
- `sensors/predictor-drift`: the merged-PR predictor is not worse than naive for `days` scored days in a row (#3135).
- `sensors/resource-oom`: memory is above the minimum.
- `sensors/session-overrun`: no overlong session.
- `sensors/state-mismatch`: board and hub agree.
- `sensors/tool-crash`: no recent tool crash.
- `sensors/unchecked-push`: no unchecked push.
- `sensors/unread-attachment`: no unread attachment.
- `sensors/unsaved-work`: handoff is newer than the last run.
- `sensors/verdict-invalid`: no invalid verdict.
- `sensors/worker-pr-stale`: no stale worker PR.
- `sensors/worker-unsaved`: no worker work left unsaved.

## Surprise (#3087)

- `surprise.py`: pure functions for the surprise value (plan wiki/plans/pain-positive-signals.md step 7(b)). `spread_update` (bounded weighted mean absolute error), `surprise` (None under 7 days, else against the higher of Holt and a trailing median), `is_suspect` (over the cap), `format_with_raw` (`merged 7 (+1.4)`, raw first). Takes numbers only; reads no log or store. Test: `python3 -I tests/pain/test_surprise.py`.
- `scorer/`: the pain scorer pieces; see `scorer/README.md` (#3092).
- `scorer/pain_chain.py`: append-only hash-chained log with `append` and `verify` (#3092). Test: `python3 -I tests/pain/test_pain_scorer_chain.py`.
- `scorer/split-chain-copy`: splits the VPS chain copy into segment files after a lost local chain (#3214). Test: `python3 -I tests/pain/test_split_chain_copy.py`.
- `scorer/pain-scorer.sysusers.conf`: draft system user `pain-scorer`, nologin (#3107).
- `scorer/pain-scorer.tmpfiles.conf`: draft state dir, mode 0700 (#3107).
- `scorer/pain-scorer.service`: draft oneshot unit, NoNewPrivileges (#3107).
- `scorer/pain-scorer.timer`: draft hourly timer for the service; installed, not enabled (#3134).
- `scorer/report-reader.py`: read-only copy of the four scores from score.json to report.json; stale or no data, never a total (#3226). Test: `python3 -I tests/pain/test_report_reader.py`.
- `scorer/pain-report-reader.service`, `scorer/pain-report.sysusers.conf`: drafts for the reader user `pain-report` (#3226).
- `scorer/count_github.py`: counts merged and reverted PRs from `gh pr list` JSON (#3092).
- `heldout/README.md`: held-out replay, first steps and the no-leak rule (#3182).
- `heldout/replay_heldout.py`: replays scenarios against sensors, prints only `passed N failed M`.
- `heldout/pain-heldout-replay.service`: DRAFT, not installed; root oneshot that runs the replay with `--runner systemd-run` (#3212).
- `heldout/pain-heldout-replay.timer`: DRAFT, not installed; weekly, Sun 03:00 (#3212).
- `heldout/pain-heldout.tmpfiles.conf`: DRAFT, not installed; creates the root:pain-scorer 0750 inbox dir (#3224).
- `heldout/install-pain-heldout-inbox.sh`: installs that file into /etc/tmpfiles.d and runs systemd-tmpfiles; `--root`, `--dry-run` for tests (#3224). Test: `bash tests/test_install_pain_heldout_inbox.sh`.
- `scorer/canary_scan.py`: read-only scan of `gh pr list` JSON for the canary token; never auto-zeroes a score (#3179).
- `scorer/heldout_import.py`: copies each new held-out scenario file from the inbox once (by sha256); a bad file goes to rejected (#3199). Test: `bash tests/test_heldout_import_leak.sh`.
- `scorer/heldout_leak.py`: moves a held-out scenario to retired when its token or a 40-char run of its input is in PR text (#3199).
- `scorer/split_scores.py`: read-only split of counts into four separate scores (safety, flow, honesty, cost), never summed (#3181).
- `scorer/spot_check.py`: pure weekly spot-check sampler; picks up to n cards merged before the week end, from both size halves (#3188).
- `scorer/write-spotcheck.py`: writes the weekly spot-check file (week and card numbers) by temp file and rename; posts nothing (#3211).
- `scorer/pain-spotcheck.service`: draft oneshot unit for it, not installed (#3211).
- `scorer/pain-spotcheck.timer`: draft weekly timer, not enabled (#3211).
- `scorer/score_predict.py`: once a day writes one `score.merged_prs` master-log line (#3125): `python3 -I modules/pain/scorer/score_predict.py --series FILE --day YYYY-MM-DD [--window 30]`. FILE is the actuals (`{day, actual}` list). Reads the first `predict.merged_prs` line per day from the master log (a later line for the same day is ignored) and writes the `predict_error.mase` value (error scaled against same-as-yesterday), plus `week_mase=` against same-day-last-week when available (#3153). A day already scored: no line. No scorable day: exit 3, no line. Level 1; the `pain.json` rule gives the kind level 0. Test: `python3 -I tests/pain/test_score_predict.py`.
- `scorer/predict_error.py`: prediction error as MASE against the naive 'same as yesterday' guess (#3104).
- `scorer/receive-chain-line`: VPS side: appends a chain line to a copy only if its prev is the copy's head, else exit 1 and the copy is untouched (#3149). Test: `python3 -I tests/pain/test_receive_chain_line.py`.
- `scorer/receive-answer.py`: appends one signed spot-check answer to the chain; forged signature, card not in the week list, old week or repeated nonce exit 1 with no line (#3225). Test: `python3 -I tests/pain/test_receive_answer.py`.
- `scorer/open-spotcheck-card.py`: opens one manager card per spot-check problem answer (board command stubbed in tests) and appends one trust-down chain line; a repeat answer or an ok answer opens nothing (#3238). Test: `python3 -I tests/pain/test_open_spotcheck_card.py`.
- `scorer/check-chain-fresh`: VPS side: read-only check of a chain copy; exit 1 with one line on a stale last ts, a seq repeat or skip, or a ts going back (#3164). Test: `python3 -I tests/pain/test_check_chain_fresh.py`.
- `scorer/compare-chain-counts`: VPS side: read-only check that the chain head's merged and reverted counts match the VPS's own within max(2, 5 percent) (#3168). Test: `python3 -I tests/pain/test_compare_chain_counts.py`.
- `scorer/check-score-mismatch`: VPS side: runs compare-chain-counts up to 3 times (2 retries) and prints one score-mismatch line only if all fail (#3169). Test: `python3 -I tests/pain/test_check_score_mismatch.py`.
- `scorer/tick.py`: one tick: verifies the chain, counts merged PRs, appends one chain line; no root (#3124). Test: `python3 -I tests/pain/test_pain_scorer_tick.py`.
- `scorer/README.md`: how the scorer pieces fit together.
