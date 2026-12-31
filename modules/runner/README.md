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
- `brief.py`: builds the brief text for a run (pure function, fixed section order). The task section adds one "overlap: #N (...) also touches FILE" line per other open card that shares a file with this card, or "overlap: none"; `read_assignments` (via `tools/assignment`, read-only) never raises, so a failed read never stops the run (#4326).
- `read-newest-failed-unit-run`: prints the journal lines of one user unit's newest failed run (by invocation id); the planner feed reads it when its window holds only newer runs (#3958).
- `heartbeat.py`: thread that renews the lease and writes the bell file for a run.
- `post-plan-to-log-issue`: drop-in PLANNER_POST_CMD (same argv as `secretary say`): posts a planner Plan on one plan-log issue per P0 card, map in STATE_DIR/plan-log.json; the P0 gets one "Plan log: #M" comment (#3684, decision 0256). Each bare @login outside code in the Plan is wrapped in backticks in a temp copy before the post (#3920).
- `outcome.py`: turns the handoff into a journal entry, pain and messages, then completes or releases the lease.
- `outbox.py`: GitHub writes that post at most once (one file per key).
- `session-brief`: brief for a session started by hand (SessionStart hook; not wired yet).
- `start-planner-run`: when workers starve, has a planner draft P0 cards and posts them (at most one post per 30 min). A post that timed out leaves a kept draft; the next run reposts it once with all its time and makes no new draft; a second timeout drops it (#3685, #3710). A delegate feed row that is already a full spec ("Plan: TITLE ... Step 1: ... Files: ... Done when: ...") becomes an item as is: a starved tick with such rows posts up to NEED of them, oldest first, with no draft; a key posted less than `SPEC_HOLD_S` (3600 s) ago is skipped (dl-aa70087f, #4434). The planner is told to keep each item under `ITEM_CLAIMS` (12) checkable claims, since the gate refuses a post over 15 (#4263). A post over the claim limit is posted in halves until each part passes; a part refused for another reason is skipped; each part is kept as `planner-last-part-N.md` in the state dir (#4250). A one-item part still over the limit drops unquoted sentences from its reasoning fields (a field's first sentence and sentences quoting a repo line stay) and retries (#4263). When the revise call keeps nothing, the quoted sentences the gate refused are dropped with no model call (#4250).
- `planner-brief.md`: the prompt `start-planner-run` gives the planner.
- `sudoers-runner-no-pam-session.draft`: sudoers `Defaults>` line `!pam_session` for the worker accounts, so a command run as a worker stays in the runner cgroup. Installed by wiki/queue/2728.steps (#3383).
- `planner-playbook.md`: how the manager plans (steps with their feed rows, gaps, order rules, card format, checks); the brief reads it if it exists (#3355).
- `collect-planner-feeds`: one JSON row per planner fact (plan steps, Queued cards outside the P0, failed units, pain, failed main CI, delegate lines, stuck points from `PLANNER_STUCK_CMD` when set, #3764) in a kept-output file; path in STATE_DIR/planner-feed.path (#3346). A delegate key once dropped as built (card title, Why line or main commit) is saved in `built-keys.txt` in the planner state dir and stays out of every later feed (#3696). A key that a `planner-pains.jsonl` row says is already on main with a file:line is recorded built the same way (#4379); `tools/worker-alarm` counts for RETIRED-KEY only the keys still out of supply. Worker -> card rows come from `tools/assignment` (key `assign-WORKER`, kind `assignment`, #4325); a failure prints "assignments: skipped (WHY)" and the other sources still run. A router overlap-skip line names its split key in a trailing "[draft KEY]" (the item's Why line, #4228).
- `p0_step.py`: `pick` hands each standby worker a different free delegate step key from the planner feed and records claims (lease P0_STEP_LEASE_S, default 3600), so no key goes out twice (#3547, part of #1728). Keys from `tools/delegate --priority user` go first (#3868). A key posted once with no card since is offered again after `PLANNER_POSTED_HOLD_S` (default 3600, #3751); a key claimed `P0_STEP_MAX_CLAIMS` times (default 2) and never posted is retired (#3735); a retired key writes a row to `CLAIMS.retired` and `tools/worker-alarm` raises RETIRED-KEY (dl-f956ce9d, #4174). A user-priority key is never retired, but past the limit with no post it is held out of supply and writes one kind "user-flag" row to the same file (RETIRED-KEY; it needs a card); it rejoins when a card, commit or post names it, or after `reset` (#4293). One split run never gets two keys that name the same repo file; the later key keeps its count and waits (#4309). `hold --open N,M --hold KEY:N,M`: a split that skipped its key because open cards change the same files gives the claim back (count - 1, never below 0); KEY stays out of `pick` and `free` while any of its cards is open (`CLAIMS.holds`). `reset` (one-shot) sets each retired key that no open card title, other feed row or main commit names back to count 0 (#4247).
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
