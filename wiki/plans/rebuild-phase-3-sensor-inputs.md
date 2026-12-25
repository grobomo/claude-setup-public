# Plan: who fills each pain sensor's input file (#2294)
<!-- Index: Phase 3 sub-plan: pain sensor inputs || plan, part of #1728 -->
Topics: deploy-and-services workers

Part of #1728 Phase 3. Decision: wiki/decisions/0185-pain-sensor-inputs.md. Sensor behaviour: see modules/pain/README.md.

## Problem
verify.py runs a sensor with PAIN_* env vars that name input files. Today nothing writes most of those files. The responder runs as a DynamicUser with no gh and no user bus, so it cannot make them itself.

## Design (one for inputs, one for detection)
- Inputs: ONE producer, `tools/fill-pain-inputs` (new). It runs as the main user, from the pain-restarts clock job (1 min tick, #3089, next to apply_restarts.py; no new timer, #1948). Each tick it writes only the inputs that are stale, as JSON or text, via temp file + rename, into one inputs dir that the responder can read (read-only for it). Sensors stay read-only and offline.
- Detection (PAIN_RAISE=1): the same timer step, after filling, runs the sensors that raise: ci-failing and tool-crash with PAIN_RAISE=1, state-mismatch with PAIN_CMD set to tools/pain-raise (it has no default). The spool is in the responder's state dir, so the main user cannot write it: the producer drops request files in a main-user outbox that the responder reads (a new intake, build card 6). Dedupe stays in fingerprint.py; test that --retry-s 0 does not re-raise each tick.
- The responder never runs gh. verify.py (step 5 adds this; today it passes no PAIN_* env) reads the inputs dir and the unit sets PAIN_* paths, including PAIN_DATA_DIR and PAIN_MEMINFO_FILE. Location: a dir under /run owned by the main user, group-readable by the responder via a fixed group (build card 1 fixes the exact path).
- Dead producer: stale files only keep old cases open; a new heartbeat sensor (step 7) raises pain if the stamp is old.
- The main user can feed false inputs: accepted, same trust as today.
- Timer: a separate ExecStart per producer step with a TimeoutStartSec and a gh timeout; one failure must not block apply_restarts or other producers.
- data-wiped: the baseline only moves up (high-water mark), so a wipe is never adopted. A missing or too-old file makes the sensor exit 1 (bad input), never "healthy".

## Inputs (INPUTS = the shared inputs dir)
Account: main = main user timer. resp = responder (read only, no producer needed). Staleness = max age before verify must refuse.

- bad-post: PAIN_COMMENTS_FILE. Producer: main, gh comments of recent PRs/cards. 5 min.
- ci-failing: PAIN_CI_RUNS_FILE. main, gh run list (all workflows). 5 min. PAIN_CMD: default tools/pain-raise (detector only).
- data-wiped: PAIN_DATA_DIR is the real log dir (read by resp, no file to make). PAIN_BASELINE_FILE: main, written once from a healthy count, updated daily. 24 h.
- duplicate-post: PAIN_POSTS_FILE. main, gh comments list. 5 min.
- guard-refused: PAIN_GUARD_FILE. main, copy of the guard refusal log tail. 5 min.
- idle-with-work: PAIN_IDLE_FILE. main, worker state + queued cards. 2 min. PAIN_IDLE_LIMIT_MIN is a setting, no producer.
- main-red: PAIN_MAIN_RUNS_FILE. main, gh run list --branch main. 5 min.
- past-due: PAIN_DEADLINES_FILE. main, tools/deadline output. 10 min.
- resource-oom: PAIN_MEMINFO_FILE. None: resp reads /proc/meminfo itself. PAIN_MEM_MIN_PCT is a setting.
- session-overrun: PAIN_PS_FILE. main, ps of claude sessions (the responder cannot see them). 2 min. PAIN_SESSION_MAX_MIN is a setting.
- state-mismatch: PAIN_BOARD_FILE and PAIN_HUB_TASKS_FILE. main, board read and hub tasks call. 5 min. PAIN_CMD: detector only.
- tool-crash: PAIN_TOOL_RESULT_FILE. main, last exit status of each timer tool. 2 min. PAIN_CMD, PAIN_RAISE: detector only.
- unchecked-push: PAIN_PUSHES_FILE. main, recent pushes + their check runs (gh). 5 min.
- unread-attachment: PAIN_ATTACHMENTS_FILE. main, attachments list vs read marks. 5 min.
- unsaved-work: PAIN_HANDOFF_FILE and PAIN_LAST_RUN_FILE. main, copied from the session dirs. 5 min.
- verdict-invalid: PAIN_VERDICTS_FILE. main, recent verdict records. 5 min.
- worker-pr-stale: PAIN_PRS_FILE. main, gh pr list for worker PRs. 5 min. PAIN_PR_LIMIT_H is a setting.
- worker-unsaved: PAIN_JOURNAL_FILE. main, each worker clone's journal. 5 min.

Settings (PAIN_*_MIN, _PCT, _H, _LIMIT) are not inputs: they have defaults in the sensor and need no producer.

## Shared rules
- One gh call per kind per tick, shared by sensors (ci-failing and main-red both use gh run list).
- Writing: temp file, then rename, mode 0644 in a 0755 dir. Staleness is the file mtime (not every input is JSON); verify.py refuses a file older than its max, the sensors do not check it. The producer must keep source mtimes where a sensor compares them (unsaved-work: cp -p).
- Gotcha: the timer tick is 1 min but most inputs refresh every 5 min: the producer keeps a last-run stamp per input.
- Bodies: bad-post and duplicate-post read comment text, so the producer keeps only ids, authors and the text the sensor matches, not full bodies.

## Plan:
1. Build tools/fill-pain-inputs: the shared writer (atomic, stamp, staleness) + tests (mutations: stale, missing, future-dated file passes).
2. Producers for the gh group: ci-failing, main-red, bad-post, duplicate-post, unchecked-push, worker-pr-stale.
3. Producers for the board group: past-due, state-mismatch, unread-attachment, verdict-invalid.
4. Producers for the host group: idle-with-work, session-overrun, guard-refused, unsaved-work, worker-unsaved, tool-crash, data-wiped baseline.
5. verify.py: pass the INPUTS paths and refuse stale files.
6. Fold into the pain-restarts clock job (decision 0225; the timer drafts are gone), then add the detector step (PAIN_RAISE=1) and its spool check.
7. Heartbeat sensor: producer stamp too old -> pain.
8. End-to-end test: a throwaway inputs dir, one sensor per group.
