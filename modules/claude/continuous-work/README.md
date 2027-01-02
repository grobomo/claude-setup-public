# claude/continuous-work

Pacing (decision 0247): a job others wait on (planner, routing, review, replies) runs from the 1-min lane or on an event, never on the slow clock lane. Lines here that give a job's own period are facts, not a wait rule.

Directives and tools so Claude keeps working on its own until you interrupt it
(plan: `wiki/plans/continuous-work.md`). Parts built so far: hooks (incl. `block-sudo-probes.py`, PreToolUse: refuses `sudo -n true` style window checks; `guard-protected-merge.py`, PreToolUse: a hand `gh pr merge` of a protected-path PR needs a "Manager: OK" review on its head commit, by the login MANAGER_LOGIN (env or board.env; unset = deny, #1545), #578, and is then still denied: use `tools/hand-merge-pr N`, which merges and runs `board verify`, #716; `remind-secretary-midturn.py`, PostToolUse on every tool: after 30 min a count-only note that secretary items wait, at most one per 10 min, never GitHub text, #580; `require-task-line.py`, PreToolUse on Bash/Edit/Write/NotebookEdit/Agent: no work before `tools/doing` sets a task line, only card commands run, #571; #626: also denied when the board snapshot shows the task card outside Now/Queued, fails open on a stale snapshot; `deny-raw-gh-comment.py`, PreToolUse on Bash: the manager may not run `gh issue comment`, `gh pr comment` or POST `gh api .../comments`; use `tools/secretary say`, #605), `deny-pipeline-actions.py`, PreToolUse on Bash: the manager session may not run `tools/hand-merge-pr`, `tools/approve-pr`, `gh pr merge` or `tools/board add ... --label worker-ok`, unless a break-glass flag file (reason + expiry, at most 4 h ahead) exists; each use is logged, #1597), `recall-notes.py`, PostToolUse on Bash/Edit/Write and SessionStart (compact): auto-recall of lessons and decisions from `tools/find-relevant-notes`, at most 3 + 2 per injection, 1400 chars, a note once per session; off with env `RECALL_OFF=1` or the file STATE/recall/off; hit log STATE/recall/hits.jsonl, #1415), the handoff, autostart + watchdog.

- **Stop** (`keep-working-on-stop.py`): when Claude finishes a reply, it is told to keep
  going with the next task (`stop-message.txt`, edit freely). Claude may stop only when its
  reply ends with a line starting `WAITING:` (nothing left, or all of it waits on you).
  A WAITING stop with a context over `IDLE_RESTART_TOKENS` (100000) is blocked once per
  session: write a handoff and restart, so wake-ups re-read a small context
  (`wiki/plans/fresh-session-before-idle.md`).
- **SessionStart** (`show-session-facts.sh`): facts that change between sessions (free
  memory, reboot needed, last config snapshot, the project board). Rules
  that never change stay in CLAUDE.md.

Ideas taken from hook-runner and context-reset (user's earlier projects); clutter left out.

## Wake button (#313)

The todo app's Wake button writes `~/.local/state/claude-setup/wake-request` and starts `claude-wake.service`. `wake-idle-claude.sh` reads and removes the file on every run; if it is under 10 minutes old and Claude is idle, it types "Wake button (automated wake-up): ..." even with an empty secretary queue. The usual guards still apply (STOP-ALL, idle file, user typing in the last 90 s). A request that finds Claude busy is dropped, not kept for later.

## Merge sweep timer (#1553)

`claude-merge-sweep.timer` runs `run-merge-sweep.sh` every 2 min: retarget stacked PRs, then merge green worker PRs (`MERGE_SWEEP_ENABLED=1` in `claude-wake.env`). It used to be a step of each wake run and took about 265 s of it, which delayed card hand-out (#1420). With the timer installed the wake run skips both steps; `MERGE_SWEEP_IN_WAKE=1` puts them back. Its log lines in `claude-work.log` start `merge-sweep: step`.

## Idle = asleep (#1087, off unless `ASLEEP_ENABLED=1` in `claude-wake.env`)

An idle Claude re-reads its whole context on every wake-up. When the idle flag is older than `ASLEEP_AFTER_MIN` (30) and nothing waits (no user item, no worker PR to review, no Wake request), `wake-idle-claude.sh` types `/exit` once and writes `STATE_DIR/asleep`. `start-claude-work.sh` does not restart a slept session. Each timer tick (no AI) checks the same wake conditions; when one holds it removes `asleep`, writes `handoff.md` (counts only) and starts a fresh Claude. `start-work` by hand also wakes it. Compare usage before and after on `wiki/usage.md`.

## Manager-off switch (#1596)

`tools/manager-off MINUTES` (max 240; `--clear`, `--status`) writes `STATE_DIR/MANAGER-OFF` (the end, epoch seconds). While it holds, `wake-idle-claude.sh` types no wake line and starts no session (board refresh, router and sweeps still run). It expires by itself: the end is capped at file mtime + 4 h, an unreadable file counts as ended, and the next tick after the end removes it and wakes as usual. For the acceptance test of P0 #1420.

Cut-over switch (#1859, Phase 6 step 7a-2): when `tools/cutover is-new board` is true, `wake-idle-claude.sh` logs one line and exits 0 at once: no flag read or written, no snapshot, no wake line, no claude. Old (or no switch tool) works as above. The comms app also writes `wake-request` (its Wake button); that is left to its own card.

## Handoff

Before a planned restart or reboot, Claude writes `~/.local/state/claude-setup/handoff.md`
(what it was doing, what to verify). The next session's start hook shows it first, then
archives it (`handoff.md.done-<time>`), so it is acted on once. Max 6,000 characters shown.

## Autostart and watchdog

`claude-work.timer` (1 min after boot, then every minute since #3876) runs `start-claude-work.sh`:
- `manager-running` (#3922): prints `lock`, `lockless PID` or `none` (same-user `claude`, not `daemon`, not `-p`/`--print`). The watchdog and the alarm `check-manager-session.py` both call it; the alarm issue no longer cc's the owner.
- a Claude holds the lock (`modules/claude/lock/cl`): nothing happens; a running Claude is never touched;
- lock free: starts `cl --continue` in tmux session `work` with a short "read the facts and
  handoff" prompt;
- waits while a package manager runs, or while `~/.local/state/claude-setup/PAUSE`
  exists (the pause expires by itself after 60 minutes);
- planned handoff restarts (`restart-claude-work.sh` touches `RESTART-HANDOFF`) are tagged `handoff` in
  `claude-work.starts` and do not count as crashes; they have their own cap of 8 per hour
  (`MAX_HANDOFF_STARTS`, alert text says "handoff restarts"); a marker older than 10 minutes is ignored;
- after a planned restart (#3876): the restart schedules two starts (1 s and 90 s, `DELAY`/`DELAY2`) and writes the ended pid into `RESTART-HANDOFF`; while the old session still holds the lock, the keeper waits up to `HANDOFF_WAIT` (120) s, and after `KILL_AFTER` (60) s sends SIGKILL to that one pid only, if it (or its `cl` parent) still holds the lock. A hand start does not wait;
- Now stays filled while the session is down (#1631): the restart sets the task line to "admin restart session" and a fresh start to "admin fresh session started" (`tools/doing`, today's admin card, best effort, 40 s cap);
- after 3 crash starts in an hour it stops and writes `ALERT-claude-work` (the start hook shows
  it). Log: `~/.local/state/claude-setup/claude-work.log`.

User commands:
```
w
```
(= `tmux attach -t work`; leave with Ctrl-b then d).
If Claude runs as its own user (#8), its tmux socket is
private to that user; attach from your account via sudo:
```
alias w='sudo -iu claude tmux a'
```
Replace `claude` with Claude's user name.

Start the manager by hand (#305), e.g. after you killed it. Do not
run plain `claude` in tmux for this: it holds no lock, so the
watchdog and the manager-down alarm cannot see it. Instead:
```
start-work
```
or, when Claude runs as its own user:
```
sudo -iu claude start-work
```
It runs `start-claude-work.sh --by-hand`: same lock, same tmux
session `work`, then attaches. The next watchdog tick sees it as
running; if it dies, the watchdog restarts it (the lock frees itself
when `cl` ends, even if a tool child of Claude is left running: flock(1), #306). Back-off does not block a hand
start. Installed into `~/.local/bin` by the installer.

You stay attached
when Claude restarts itself: the pane shows "Pane is dead" for up to
20 s, then the new Claude. Before updates, pause it:
```
S=~/.local/state/claude-setup
touch $S/PAUSE
```

## Task line timer (#545)

The clock fast-lane job `modules/clock/user-jobs-fast.d/task-line-writer` (every 5 min, `every: 5` on the 1-min lane; was a 5 min timer until #2590) runs `write-task-line-from-transcript.py`: it reads the last 40 steps of the manager's newest transcript (Bash descriptions, file base names, Claude's short text; never commands, paths or tool output), asks Haiku once for "#N short phrase", and sets the task line only when the card number changed. Transcript unchanged or idle over 15 min: no model call. Model failure: the old line stays. Cost (estimate, not measured): about 6k input + 0.5k output tokens a call; Haiku 5.5 is $0.10 / $0.50 per million (https://platform.claude.com/docs/en/about-claude/pricing), so about $0.001 a call, at most 288 calls ($0.29) a day, less when the manager is idle. How it fits the status line: `wiki/howto/status-line.md`. #626: a new card must be in Now or Queued in the board snapshot and then goes through `tools/doing` (open-issue check + sync-now); refused = old line kept. A card another worker is pinned to is never set (`#N is pinned to W; kept`, #4163, RCA 0066). If the current card sits in Queued (an idle spell moved it out of Now), it runs `board sync-now`. `board move`/`verify` of the card on your own task line clears the line.

## Needs-you sweep (#575)

The clock job `modules/clock/jobs.d/sweep-needs-you` (every tick, 15 min since #1442; #2525) runs `sweep-needs-you.py`. It lists the cards in the app's "Needs approval" and "Needs decision" groups (it imports `modules/comms-app/serve-comms-app.py` and uses its `open_asks` and `card_group`, so the rule is never copied) and writes one row (kind `needs-you`) to `worker-flags.jsonl`, which the manager's stop hook shows, when: more than 3 cards wait, a card waits more than 24 h, or 2+ approval cards ask for gsu (fold them into one approval-queue run, #559). The row lists each card with its ask (question line and options), oldest first, so the manager decides what decision 0069 allows and merges the rest. A flag is written only if it holds a card not flagged in the last 24 h (state: `needs-you-sweep.json`). The wait clock starts when the sweep first sees a card. `sweep-needs-you.py --card N` moves one Waiting card with no open ask at once; `tools/secretary relay` calls it after it posts a reply without an ask marker (#1442). A GitHub rate limit ("rate limit" in the error) is a skip: one `SKIP sweep-needs-you: rate limited: ...` line, no row, no move, exit 0; any other read error exits 1 (#3959). Try it without writing: `python3 -I sweep-needs-you.py --dry-run`. Test: `tests/test_sweep_needs_you.py` (fake GitHub and board, real app rule).

Flag order (#2105): the stop hook shows a secretary item before new worker flags, except when a flag has waited more than `FLAG_MAX_WAIT_S` (env, default 900 s): then the flags come first, so a steady stream of secretary items cannot hide them for hours. Each flag is still shown once.

Auto-queue (#1111): the same sweep moves a "Waiting on user" card with no open ask (the app's `ask_kind` over all its comments and body) to Queued with `tools/board answered N`, once it saw no ask on 2 runs at least 15 min apart, and logs `sweep-needs-you: #N Waiting -> Queued (no open ask)`. A card with an open secretary reminder (secretary DB items row: kind reminder, status waiting, read only; `SECRETARY_DB`) stays in Waiting on user and logs `#N stays Waiting (open reminder)` (#3916). Pending approval cards are handled by the next rule.

Pending approval check (#1115): a card in "Pending approval" must have a pending item a script can see: (a) `wiki/queue/N.steps` on main, (b) a workflow run waiting for approval that names #N (title or head commit), or whose card N is in `wiki/queue/deploy-requests.json`, (c) an open ask of kind approval (a user action). None of them on 2 runs at least 15 min apart (state key `nopend`): `tools/board answered N` plus one secretary say "No pending approval found (no steps, no waiting run, no open ask); back to Queued". If GitHub cannot be read, nothing is moved. `--dry-run` prints only. Repo: `PUBLIC_REPO` (env, then board.env).

## Secretary job: retry, skip, reason line (#835)

The clock fast-lane job `modules/clock/user-jobs-fast.d/secretary` (every 2 min; was `secretary.timer`, retired: `retired-units.d/secretary`) runs `run-secretary.sh`: collect, qa-close, relay, then L2 triage. Each step gets one retry after 5 s (`RETRY_SLEEP`). If a GitHub/network/lock blip (HTTP 5xx, i/o or TLS timeout, connection reset, `database is locked`, 60 s timeout, GraphQL `Something went wrong while executing your query`) still fails, the run logs `skipped: REASON` and exits 0, but does not write `secretary-last-ok`, so the heartbeat still shows a long outage. Any other error exits 1 with one `secretary: FAILED STEP: REASON` line on stderr, so the clock log shows why (#835). REASON is the last non-empty stderr line of the step; only with no stderr is it the last stdout line, so a success line printed before the error never hides it (card NC of #1728, decision 0069). Test: `tests/test_run_secretary.sh` (B1-B6).

## QA notes timer (#1378)

The qa-notes job is a clock job (`modules/clock/user-jobs.d/`, every 15 min, timeout 300 s) that runs `tools/write-qa-notes --hourly` (#1076). The tool skips unless its last run is at least 55 min old, so notes go out about once an hour. It used to run inside the secretary, then in its own `qa-notes` unit pair (retired: `retired-units.d/qa-notes`). Test: `tests/test_clock_job_qa_notes.sh`.

## Approval queue timer (#683)

The clock user job `modules/clock/user-jobs.d/queue-ask` (each cleanups run, 15 min; was `queue-ask.timer` every 10 min until #2528) runs `run-queue-ask.sh`: `tools/approval-queue queue-ask` with REPO from `board.env`. It stages the gsu plan and keeps ONE ask on the "Approval queue" issue for the Pending approval cards. queue-ask compares the card-set hash with the newest ask on that issue: same set -> no new comment. One log line per run in `~/.local/state/claude-setup/queue-ask.log`. A failure queues one secretary `alert` (local item); the next alert comes only when the error text changes or after a good run (state: `queue-ask-failing`). Run it now by hand: `sh run-queue-ask.sh`. Test: `tests/test_approval_queue_ask.sh` (W1-W9).

## Parts

Every tracked top-level file or folder, one bullet each (checked by `tests/test_claude_continuous_work_readme_parts.sh`).

Hooks (Claude Code):
- `block-sudo-probes.py`: PreToolUse; refuses `sudo -n true` window checks.
- `block-user-systemd-verify.py`: PreToolUse; refuses `systemd-analyze --user verify` without its own XDG_RUNTIME_DIR.
- `limit-manager-item-reads.py`: PreToolUse (all tools); after 8 tool calls on one given secretary item with no hand-off (delegate, secretary done/defer/say, board add, approve-pr), the manager's next read of tools/ or modules/ code or logs is denied with "hand it off"; gh pr view/diff/checks are never denied, #4574.
- `deny-own-work-while-workers-idle.py`: PreToolUse (Bash, Edit, Write, NotebookEdit); while a worker-alarm idle line (LOW-SUPPLY, ALL IDLE, NO CARDS, LOW-BUSY) is due, the manager may not run tests or podman or edit the repo until it delegates and sets a follow-up, #3535 (decision 0250).
- `deny-pipeline-actions.py`: PreToolUse; the manager may not merge or approve by hand.
- `deny-raw-gh-comment.py`: PreToolUse; the manager comments through `tools/secretary say`.
- `guard-manager-ok.py`: guards the "Manager: OK" review.
- `guard-protected-merge.py`: PreToolUse; a hand merge of a protected-path PR is denied.
- `keep-working-on-stop.py`: Stop hook; tells Claude to go on.
- `skeptic_stop.py`: loaded by `keep-working-on-stop.py` (#4715, dl-39e590a9); blocks once per turn when a reply agrees with a user claim with no checking tool after it, when "the user said" goes into a command with no earlier check, or when a community/web-based recommendation lacks `Checked:` and `Dissent:` lines.
- `ask-check.py`: loaded by `keep-working-on-stop.py` (#4783, dl-2894f24f); blocks a manager question to the user unless it names a goal or a login; each block is logged to `ask-gate-blocks.jsonl` for the daily count in session facts.
- `mark-board-working.sh`: UserPromptSubmit; a turn starts, so Claude is working.
- `post-direct-chat.py`: UserPromptSubmit helper (#4000); posts a direct chat from the user as a card comment via `secretary say`.
- `open-direct-chat-card.py`: UserPromptSubmit (#4589); a new direct chat opens a manager card and sets the task line; a follow-up within 30 min, the same text twice, opens none; a correction always gets its own card.
- `recall-notes.py`: auto-recall of lessons and decisions.
- `record-claude-status.py`: PreToolUse; saves what Claude does now for the status line. A missing `status_log.py` only loses the history, never the status (#4135, RCA 0058). `--pinned N` prints the other worker whose PIN file holds card N (#4163).
- `status_log.py`: appends each status step and task change to a per-agent log, rotated by size.
- `remind-secretary-midturn.py`: PostToolUse; a count-only note that secretary items wait.
- `require-task-line.py`: PreToolUse; no work before `tools/doing`.
- `require-memory-enforcer.py`: PreToolUse (Write/Edit); a feedback memory must keep an `Enforced by:` line (#4004).
- `watch-midturn.py`: PostToolUse (manager only); prints `WATCH: N due: ID OWNER QUOTE` at most once every 10 minutes for due watch notes (#4988).
- `worker-p0-notice.py`: worker PreToolUse; delivers a P0 notice once.

Scripts and data:
- `install-continuous-work.sh`: installs hooks and units; `undo` removes them.
- `install-worker-user-units.sh`: installs the worker user units before each run.
- `worker-user-units.txt`: units every worker needs (`BASENAME MODULE_DIR`).
- `not-installed-units.txt`: units not installed on purpose until a card ships.
- `off-until-units.txt`: units left off until a gate card closes.
- `retired-units.d/`: one file per retired unit, named OLD, one line `OLD NEW CARD` (#2050, #2568). OLD = a unit base name whose own .timer and .service the installer removes; NEW = the timer that runs that job now. Read by install-continuous-work.sh, install-worker-user-units.sh and tools/write-qa-notes.
- `retire-units.sh`: `retire-units.sh DIR UNIT_DIR` disables and removes each unit listed in retired-units.d that is still installed, prints `OLD retired (#CARD)`, refuses bad names, and runs `reset-failed` on the old unit names so a failed one does not stay "not-found failed" (the .service is kept when a .path still uses it; #4088, RCA 0047); tools/deploy-main runs it at every deploy (step 7g, #2574, decision 0195).
- `fleet-busy-fact.py`: formats the fleet busy fact for the session facts.
- `p0-support.py`: the P0 support watch (#4497, decision 0318): for a P0 signal over its threshold (fleet-busy, planner-gap, approval-age); approval-age counts 12 h from the card's move into Pending approval (`status_at`, else `updated`) and re-reads the board (`tools/board cards-json`) when its cache is over 1 h old, no signal if that fails (#4613, RCA 0146) `--facts` shows the open `p0-support:SIGNAL` delegate key or `none for SIGNAL` plus a rule break; `--stop` feeds the Stop hook; `--key` feeds the status line. Test: `tests/test_p0_support.sh`.
- `sync_now_gate.py`: run by run-merge-sweep.sh and wake-idle-claude.sh; runs `board sync-now` only when the task lines, P0 file or running routes changed, or the last good run is over 30 min old, never while gh is blocked (#4746, RCA 0178). Test: `tests/test_cards_json_cache_readers.sh`.
- `planner-facts.py`: formats the "Planner 24h" line of the session facts (card 3350 of #1728): P0 cards filed in 24 h (`split: #1728 by W: #A` lines in claude-work.log; planner = title names a planner-ticks key, else manager; card 3388), adopted, delegate open (a `tools/delegate` line with no card title naming its key), last tick (`$PLANNER_STATE_DIR`, else `~/.local/state/planner-run`); a missing file shows unknown.
- `render-workers-slice.sh`: prints `claude-workers.slice`, sized from RAM.
- `restart-claude-work.sh`: planned restart with a handoff.
- `token-usage-agent.md`: prompt of the 4 h token report agent; reads `tools/report-token-usage` output (#4736)
- `run-ci-health.sh`: runs the CI health jobs under one lock.
- `run-merge-sweep.sh`: retargets stacked PRs, merges green worker PRs.
- `run-queue-ask.sh`: stages the approval queue ask.
- `run-secretary.sh`: collect, qa-close, relay, triage.
- `run-secretary-l2.sh`: L2 triage of each issue, as its own unit started by `run-secretary.sh` (#3440).
- `run-weekly-process-note.sh`: the weekly process note.
- `show-session-facts.sh`: SessionStart; facts that change between sessions (also follow-ups waiting for a deploy, #3945, and the oldest open manager wait, #4067).
- `start-claude-work.sh`: the watchdog start of the manager session.
- `start-work`: starts the manager by hand.
- `skeptic-check.py`: run first by the Stop hook (#4709, decision 0335): blocks a reply that opens by agreeing with the user's claim when no check (Bash, Read, Grep, Glob, WebSearch, WebFetch, Agent) ran after that chat, unless the reply says it is unchecked; blocks a `tools/delegate` that repeats "the user said X" with no check before it; blocks a recommendation after web or Reddit research that lacks a "Checked:" line and a "Dissent:" line. Fails open. Test: `tests/test_skeptic_check.sh`.
- `stop-message.txt`: the text the Stop hook sends.
- `sweep-needs-you.py`: the needs-you sweep (run by a clock job).
- `user-corrections.py`: library + CLI; a user correction needs an RCA page (`--facts`, `--open`), #4370.
- `user-key-facts.py`: called by `show-session-facts.sh` (#4797); names a user-priority key with no card after 60 min ("user key no card: KEY N min"), read from the planner feed. Test: `python3 -I tests/runner/test_user_key_facts.py`.
- `wake-idle-claude.sh`: wakes an idle Claude.
- `watch_notes.py`: library; shared manager watch list notes (one JSON file each, atomic writes, closes only when its check exits 0), #4747.
- `write-session-state.py`: writes a summary of the current session.
- `write-stop-rules-bundle.sh`: joins `stop-rules/*.yaml` into one file.
- `write-task-line-from-transcript.py`: sets the task line from the transcript.

Systemd units (each timer starts the service of the same name):
- `claude-merge-sweep.service`: the merge sweep.
- `claude-merge-sweep.timer`: every 2 min.
- `claude-wake.service`: the wake tick.
- `claude-wake.timer`: starts claude-wake.service.
- `claude-work.service`: the manager autostart.
- `claude-work.timer`: boot + every minute.
- `deploy-main.service`: deploys main after a merge.
- `deploy-main.timer`: starts deploy-main.service.
- Clock user job `modules/clock/user-jobs.d/ux-walk-trigger` starts a UX walk (was `ux-walk-trigger.service` and `.timer`; retired in #2606).

Folders and docs:
- `README.md`: this page.
- `flow-actions/`: actions the flow line starts on an alarm (own README).
- `stop-rules/`: rules the Stop judge checks (own README).
- `tests/`: tests of the hooks and scripts above.

## Safety

- **Esc always wins:** Stop hooks do not run when you interrupt.
- **Built-in brake:** after 8 blocks in a row without a tool call, Claude Code ends the turn
  (`CLAUDE_CODE_STOP_HOOK_BLOCK_CAP`).
- **A running ship waits (#188):** Queued cards do not block a stop while `tools/ship` runs (not `--plan`); the ship's exit wakes Claude, and the repo must not change mid-ship. Only this user's ships count, and only for `SHIP_WAIT_MAX_MIN` (30) minutes (#185).
- **Fails open:** if the hook itself breaks, Claude is allowed to stop; the error is logged.
- Log: `~/.cache/claude-setup/work-hooks.log (name kept)`.

Source for all hook behavior: https://code.claude.com/docs/en/hooks (read 2026-12-06).

## First-time steps

```
M=~/claude-setup/modules/claude
cd $M/continuous-work
bash tests/test_work_hooks.sh
sh install-continuous-work.sh
```
Then start a new Claude session (or check `/hooks`). Undo:
```
sh install-continuous-work.sh undo
```
The installer backs up settings to `settings.json.bak-continuous-work`.

Undo keeps the jobs folded into weekly-report (now `claude-usage-report`) and their three units (`weekly-report.service`, `weekly-report.timer`, `weekly-report-failed.service`): the weekly-report installer owns them (#2871). Turn one off with `install-weekly-report.sh --off NAME`.

## Worker user units (#1202)

`worker-user-units.txt` lists systemd user units every worker needs (format `BASENAME MODULE_DIR`). `install-worker-user-units.sh` runs before each worker run (tools/route-start): it copies `NAME.service`/`NAME.timer` to `~/.config/systemd/user/` when the content differs, runs `daemon-reload` once if anything changed, and `enable --now` the timer if not enabled. One line per unit on stderr (the run's .err file), e.g. `user-units: clean-own-tmp ok`. It never fails the run. Test: `bash tests/test_install_worker_user_units.sh`.

## Env file comments (#1413)
`claude-wake.env` is read by systemd `EnvironmentFile=`, which only treats a whole line starting with `#` or `;` as a comment. `A=1  # note` sets A to `1  # note`. Put comments on their own line. `tools/lint-env-files` finds the env files from the units and flags such lines; the wake tick logs them as `env lint:` and the installer runs it at the end.

## Token monitor (#4745, part of #1728)
- `watch-session-tokens.py` (plain script, no AI; `wake-idle-claude.sh` runs it on every tick, #4766): reads the newest transcript and writes `restart-wanted` in the state dir when 2+ compactions fall in the last 60 min or the context is near 150k tokens. One row per mark in `restart-wanted.log`.
- `precompact-save-state.py` (PreCompact hook): saves `precompact-state.md` and sets the same mark. Not yet registered in settings; the Stop-hook side that reads the mark waits for the card that edits `keep-working-on-stop.py` (dl-f7a31747).
- `show-session-facts.sh` prints "Compactions per session-hour" and the mark. Test: `bash tests/test_watch_session_tokens.sh`.
