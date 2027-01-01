<!-- Index: modules/runner README || what each runner part does, how to run it (#2364) -->
# Runner

Runs one hub task at a time as a `claude -p` session, with a lease, a heartbeat and an outcome. Plan: [wiki/plans/rebuild-phase-4.md](../../wiki/plans/rebuild-phase-4.md). Walk-through: [wiki/howto/run-a-task-through-the-runner.md](../../wiki/howto/run-a-task-through-the-runner.md).

## First steps

Nothing is installed (see Units and status), so start with the tests and one pass by hand:

1. Run the tests: `python3 -I tests/runner/test_limiter.py` and `python3 -I tests/runner/test_dispatch.py`.
2. Read `slots.json`, then run one dispatcher pass as shown under "Run one task by hand".
3. Check: the pass prints what it did and exits; no output about a lease means no task was ready.

## Files

- `dispatch.py`: one pass over the ready tasks, then exit. Claims a lease and starts `run-task`.
- `limiter.py`: may a run start now? Checks slots, free RAM, GitHub calls left. Says admit, wait or refuse.
- `run-task`: runs ONE claimed task once: run dir, brief, `claude`, outcome. Writes `job.started`, then `job.done` or `job.failed` (exit 143, timeout, bad handoff) to `tools/master-log` (part jobs, subject ROLE:TASK); best effort, never changes the exit code (#2938). Refuses to start (exit 2, no `claude -p`) when `claude --version` is below the pin `MIN_CLI` 2.1.295 or unreadable (#3015, decision 0144).
- `handoff_schema.py`: the one report schema (status done, continue or blocked, summary, questions) a worker run ends with; `run-task` and `tools/route-start` pass it as `--json-schema`, the router reads it back (#4519).
- `brief.py`: builds the brief text for a run (pure function, fixed section order).
- `read-newest-failed-unit-run`: prints the journal lines of one user unit's newest failed run (by invocation id); the planner feed reads it when its window holds only newer runs (#3958).
- `heartbeat.py`: thread that renews the lease and writes the bell file for a run.
- `post-plan-to-log-issue`: drop-in PLANNER_POST_CMD (same argv as `secretary say`): posts a planner Plan on one plan-log issue per P0 card, map in STATE_DIR/plan-log.json; the P0 gets one "Plan log: #M" comment (#3684, decision 0256). Each bare @login outside code in the Plan is wrapped in backticks in a temp copy before the post (#3920).
- `outcome.py`: turns the handoff into a journal entry, pain and messages, then completes or releases the lease.
- `outbox.py`: GitHub writes that post at most once (one file per key).
- `session-brief`: brief for a session started by hand (SessionStart hook; not wired yet).
- `start-planner-run`: when workers starve, has a planner draft P0 cards and posts them (at most one post per 30 min). A post that timed out leaves a kept draft; the next run reposts it once with all its time and makes no new draft; a second timeout drops it (#3685, #3710). Before the first post each `PATH:LINE says: "TEXT"` quote is checked against that line on origin/main; a quote not there is cut (log "quote not on origin/main, dropped: PATH:LINE") and an item left with an empty field is dropped (#4481). Refused twice by the claim gate: the quoted refused lines are cut and the draft (`planner-last-draft-4.md`) is checked once more instead of dropped (#4551). A tick row that dropped refused items keeps `refused`: key -> up to 3 gate reason lines of 300 chars (#4588).
- `planner-brief.md`: the prompt `start-planner-run` gives the planner.
- `sudoers-runner-no-pam-session.draft`: sudoers `Defaults>` line `!pam_session` for the worker accounts, so a command run as a worker stays in the runner cgroup. Installed by wiki/queue/2728.steps (#3383).
- `planner-playbook.md`: how the manager plans (steps with their feed rows, gaps, order rules, card format, checks); the brief reads it if it exists (#3355).
- `collect-planner-feeds`: one JSON row per planner fact (plan steps, Queued cards outside the P0, failed units, pain, failed main CI, delegate lines, stuck points from `PLANNER_STUCK_CMD` when set, #3764) in a kept-output file; path in STATE_DIR/planner-feed.path (#3346). A delegate key once dropped as built (card title, Why line or main commit) is saved in `built-keys.txt` in the planner state dir and stays out of every later feed (#3696). Delegate rows come in three bands, each in file order: user priority, then supply fixes (the fact names p0-support:, start-planner-run, p0_step.py, route-cards-to-workers, route-start, check-claims, claim_gate.py, "claim gate" or "follow-up of #4434", #4570; or a P0 card as `p0-of-N`, `p0 of #N` or `p0 card #N`, #4633), then the rest. A post followed within 30 min by a failed split line in the router journal (`PLANNER_FEED_SPLITLOG_CMD`) is not counted as posted, nor is any post before 2026-12-31 22:50Z (`PLANNER_FEED_COUNT_FROM`, a one-time re-offer) (#4687).
- `p0_step.py`: `pick` hands each standby worker a different free delegate step key from the planner feed and records claims (lease P0_STEP_LEASE_S, default 3600), so no key goes out twice (#3547, part of #1728). Keys go in three stable bands: `tools/delegate --priority user` keys (#3868), then supply keys (title or fact names p0-support:, start-planner-run, p0_step.py, route-cards-to-workers, route-start or check-claims, #4578), then the rest. A key posted once with no card since is offered again after `PLANNER_POSTED_HOLD_S` (default 3600, #3751); a key claimed `P0_STEP_MAX_CLAIMS` times (default 2) and never posted is retired (#3735) unless it is a user-priority key; a retired key writes a row to `CLAIMS.retired` and `tools/worker-alarm` raises RETIRED-KEY (dl-f956ce9d, #4174). `file-cards` (env P0_STEP_BOARD set) files one Queued card "KEY: request" through `board add` per user key at the claim limit or over 12 h old with no card; a key named by a card title or body (#4514), a main commit, another feed row or `CLAIMS.carded` is skipped. A filed card gets label `p0-of-N` while the router's P0 file names card N, else `worker-ok`, and older filed cards with neither are relabeled (#4561). It runs outside `pick` (#4488) as its own clock job `p0-file-cards` ([user-jobs-fast.d](../clock/user-jobs-fast.d/README.md), #4624). `named --keys K,K` prints the keys a card or `CLAIMS.carded` names (#4624).
- `probe-claude-p-system-unit.sh`: root probe: `claude -p` in a system unit with User= and MemoryMax (1G, then 64M oom-kill); queued by wiki/queue/2782.steps.
- `read-worker-user-bus.sh`: read-only root diagnosis of one worker account user bus (busctl, dbus-broker journal, AVC denials); queued by wiki/queue/2814.steps.
- `extract-planning-turns`: prints the tool steps before each manager Plan turn in session JSONL, scrubbed (card NK of #1728).
- `pain-standin`: stand-in pain receiver; writes one spool line per new pain case until the real responder replaces it.
- `slots.json`: limiter numbers and the worker account slots.
- `roles/`: one JSON per role (builder, planner, reporter, reviewer, secretary): claude argv and limits.
- `runner.service.draft`, `runner.timer.draft`: dispatcher units, one pass per minute.
- `install-runner-units.sh`: renders the two unit drafts for this account into a temp dir and prints the sudo plan (cp, daemon-reload, enable); never runs sudo; refuses a draft without `KillMode=process` (#3290, decision 0229).
- `install-runner-units-root.sh`: root install of the two units for MANAGER (the gsu step; tests run it unprivileged with ROOT set): checks the name and its /home, refuses a draft without `KillMode=process` or a symlinked unit path, writes 0644 via temp + mv, then daemon-reload and `enable --now runner.timer`; `--undo` removes them (#3301).

## Order of a task run

dispatch -> limiter -> run-task -> outcome -> outbox

1. `dispatch.py` lists ready tasks and counts failed attempts.
2. `limiter.py` decides admit, wait or refuse.
3. `dispatch.py` claims the lease and starts `run-task`.
4. `run-task` builds the brief (`brief.py`), runs `claude` and keeps the heartbeat (`heartbeat.py`).
5. `outcome.py` writes the handoff and ends the lease.
6. `outbox.py` sends any GitHub write once.

## Run one task by hand

Each script has its usage in its top docstring. Run one dispatcher pass against a hub socket:

    R=modules/runner
    python3 -I $R/dispatch.py \
      --sock HUB_SOCKET

Run one claimed task (the dispatcher normally does this):

    python3 -I $R/run-task \
      --task ID --lease ID \
      --role builder \
      --sock HUB_SOCKET \
      --run-dir DIR

The how-to above has the five exit scenarios and the tests.

## Units and status

Not installed. Every unit is a draft and installing it is a manager step.

- `runner.service.draft` and `runner.timer.draft`: the `.draft` suffix means not installed; install drops it. They are a system unit pair (`User=`, `MemoryMax=1G`, `HOME` set), per the spike in `wiki/howto/claude-p-in-unit-spike.md` (#2724). Whether `claude -p` keeps its login in a unit is still unproven there. `tests/runner/test_unit_drafts_match_spike.py` checks the drafts.
- `start-planner-run` runs from the clock user job `modules/clock/user-jobs-fast.d/planner-run` every 5 min (#3527) (#2620); its old timer drafts are gone.
