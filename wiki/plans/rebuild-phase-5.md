# Plan: rebuild Phase 5 (move the roles over in pairs) (#1796)
<!-- Index: Rebuild Phase 5 sub-plan || draft, part of #1728: board import, three pairs of roles shadow, cut over, retire -->
Topics: board-and-github workers testing

Status: draft. Start only if the manager accepts it on #1728.

Sub-plan for Phase 5 of wiki/plans/rebuild-master-plan.md (plain text: that plan is not on main yet, it is in PR 1547). Read its sections 6.8, 6.9, 6.10, 6.13, 7, 11, 12, 13 and 16 first. Part of #1728. Sibling sub-plans, on main: [Phase 1](rebuild-phase-1.md) (hub, harness), [Phase 2](rebuild-phase-2.md) (clock, deadman, repair run), [Phase 3](rebuild-phase-3.md) (pain), [Phase 4](rebuild-phase-4.md) (runner, hooks, ingest, session brief). The spike report is wiki/reports/rebuild-spike-1728.md.

## Scope and exit (from the master plan, verbatim)

> Phase 5, move the roles over in pairs (11 days). Its first day also does a one-time import of the board into the hub (exit: the imported cards match the board). Pairs, in order: replies and reports; review and OK, and merges; builds and planning. Each pair: shadow, cut over, retire the old parts, then 3 clean days; the next pair's shadow runs during those 3 days. That is a day to shadow the first pair, then 3 days per pair (cut over and retire on the first of them), and a last day to measure the targets: 11 days. Targets: reply p95 under 30 min, OK to merged p95 under 60 min, workers busy 80% or more, no user item older than 60 min.

Exit tests (each runs on the harness first, then live):

- X0: the imported cards match the board.
- X1, X2, X3: for each pair, the shadow gate passes; the cut-over switch works and switches back within one tick; the retired parts are gone; 3 clean days.
- X4: the four targets hold on the last day.

## Design

### Principles

- A pair moves in four moves: shadow (new part runs, writes nothing), cut over (flip one switch), retire (old parts become no-ops at once, deleted after the clean days), clean days. Master section 11 (strangler) and Rule 10 (subtract).
- One switch per pair, one writer at a time. The old part and the new part both read the switch; the new part reads it again right before each write.
- Phase 5 changes the live system. Every step that does is marked "live" below, and each live change by the manager gets a row in the private server changelog (CLAUDE.md). Build-only steps add files and tests and touch nothing live.
- Board writes stay with the old tools until Phase 6 (master section 15, "Two writers during the move"). Phase 5 adds no second board writer: in pair 3 a thin shim calls `tools/board` (see Pair 3).
- Code against the contract in `modules/hub/contract/hub-api.json` (Phase 1). A route Phase 5 needs and the contract lacks is a contract-and-stub PR first (the Phase 1 rule).

### The cut-over switch (used by all three pairs)

A flat local file per pair, `$STATE/cutover/PAIR` (PAIR is `replies`, `review`, `builds`), holding one word: `old`, `shadow` or `new`. A missing, empty or unknown value reads as `old` (fail to the system that works today). Written only by `tools/cutover PAIR WORD` (atomic rename; it adds a journal entry through the hub, or to the local spool when the hub is down). A flat file, not a hub field, because the old parts are shell and Python timers that must not depend on the hub, and a hub outage must not strand the switch (the same reason as master 6.6).

- Old parts: at the start of each pass, if the switch is `new` they log "cut over to the hub" and exit 0 (a no-op). That is "retired" on day one: it takes no files out and loses nothing, and the old behavior is back as soon as the switch says `old`.
- New parts: `shadow` means no-write mode (writes go to the shadow outbox, a file, never to GitHub or the board); `new` means writes go out. The outbox checks the switch at send time, so a part started before the flip cannot post after it. A race of one post is covered by the idempotency key and, for replies, the claim gate (one winner).
- Switch back within one tick: `tools/cutover PAIR old`. The old timers run every 1 to 2 minutes (secretary, wake, route-now and merge sweep, from the unit files in modules/claude/continuous-work), so the old part acts on its next pass; the clock tick is 15 min, so "one tick" is met with room. Tasks the new part already held stay in the hub, and the old part picks the work up from its own queue: the secretary queue keeps every item until `secretary done`, a PR keeps its state on GitHub, a card keeps its column.
- Delete after the clean days: the files, units and installer lines of the old parts are removed by a "delete" PR after the pair's 3 clean days, not on cut-over day. This differs a little from the master's order ("retire, then 3 clean days") because a deleted file cannot come back within one tick. The old part does nothing from day one, so every effect of retiring is already there. Open question 1.
- Break-glass: the manual tools (`tools/secretary say`, `tools/hand-merge-pr`, `tools/approve-pr` and the others) stay until Phase 6 (master 6.11). Using one during clean days makes that day dirty (below).

### Shadow framework (shared)

A ledger table in the hub journal (entry type `shadow`; Phase 4 proposes the journal entry types): one row per compared item, `pair, key, old outcome, new outcome, class`. Classes: `match`, `missing` (old acted, new did not within its deadline), `extra` (new would act, old did not), `differs` (both acted, differently), `unsafe` (new would do something the old one refused: merge a PR, approve, close a card, post a reply the claim gate refused), `invalid` (new produced no valid handoff). Counting: each item counts once, in its worst class. `tools/shadow-report PAIR` prints counts and the gate result. Shadow runs take a limiter slot, run in no-write mode (the fake gh from the harness, a file outbox live), and at most one pair is shadowed at a time (master 11); the limiter caps their RAM. Reading old outcomes is read-only: the secretary log, GitHub reviews and comments, the merge sweep's log lines, the router's heartbeat file.

Gate to cut over, every pair: 0 `unsafe`; 0 `missing` and 0 `invalid` over the last 24 h of shadow; the pair's agreement bar below; at least 20 compared items or 24 h, whichever is later (a quiet day cannot pass on 3 items); and the manager has read the report on #1728 (the one human step; the cut-over flip itself is the manager's, or a worker card the manager files).

### Clean days (shared)

`tools/phase5-measure --clean PAIR` reads hub events and local logs and prints, per 24 h window since cut-over, `clean` or `dirty` with the reasons. A day is clean when all hold: no open pain case with an owner in the pair's roles that was open more than 60 min; no break-glass tool use for the pair's work (logged by the tools); no switch flip; no restart of the hub or dispatcher by the watchdog for the pair's parts; the pair's metric inside its target (below). Three clean days in a row finish the pair. A dirty day resets the count to zero; the fix runs and the count restarts the next day. The 11 days are a target (master section 10): a dirty day moves everything after it by a day, and that is said on #1728, not hidden.

### Board import (day 1, one time)

What is read: through `tools/board` (the project items) and the REST issues listing of the board repo, read-only. Per open card: number, title, body hash, column (Status), labels (P0-P3, worker-ok, manager, blocked, others), the assigned worker if any, the linked PR number if any, created and updated times, and the comment count. Closed cards and Done are not imported (they carry no work); the import counts them and stores only the number of the last Done card as a watermark.

What is written: one hub task per card, idempotency key `board-card-N` (a second import changes nothing). Mapping (a table in code, with a test): column Queued with `worker-ok` gives a `builder` task; `manager` label gives a `manager` task type (reply, review, plan or decide, set by its label); Verify gives a `review` task if a PR is open, else a note; Parked and Waiting give a task held with a reason. Priority comes from the P label. Every imported task is created with a hold reason `imported` and is not dispatchable: the dispatcher skips held tasks until the builds pair is cut over, so the import cannot start work twice (the old router still owns dispatch). If the contract has no hold field, the first step adds an additive one (contract PR first).

How "the imported cards match the board" is checked (`modules/import/verify.py`, exit test X0): read the board again and compare with the hub, per card: present, title, column, label set, priority, linked PR. Output: the counts of cards on the board, cards in the hub, and each mismatch with its field. The pass rule: zero cards missing either way and zero field mismatches, except changes made after the card's own `updated_at` is newer than the import start (those are listed as "changed since", re-read once, and must match then). The intended mapping gaps (Done cards, held tasks) are not mismatches: the check compares the open cards only. It runs at the end of the import and again every tick of day 1, then daily until Phase 6.

A card made or changed during the import: the import records `T0` (its start) and the board's newest `updated_at` it saw. After the main pass, a catch-up pass reads every issue with `since=T0` and imports or updates them, then repeats until a pass finds nothing new (at most 5 passes; more means the board is churning and the run fails loudly). After that, the board follower (`modules/import/follow.py`, a small timer using the same read and mapping) keeps the hub in step from board to hub, one way, until Phase 6 turns the projection around. A card made by a worker, the router or the user between import and cut-over of the builds pair therefore appears in the hub within one follower pass, with the same hold reason. The mutation for this test is a catch-up that uses `created_at` instead of `updated_at`.

### Pair 1: replies and reports

Parts today: `tools/secretary` (collect, next, done, say, defer, react; the claim gate; `tools/check-claims`), `secretary.timer` and `run-secretary.sh`, `claude-wake.timer` and `wake-idle-claude.sh` (types a wake line into the manager's tmux; the idle flag file; the Wake button's `wake-request` file), `queue-ask.timer`, and the automated writers that pass the claim gate: `qa-notes.timer`, `weekly-process-note.timer`, `github-review.timer`, and the major digest (`tools/post-major-digest`). Step 6 starts by listing every writer that posts to a card through the claim gate (grep of the units and tools), so the list in this plan is the start and the PR's list is the truth.

New path: ingest (Phase 4) turns each new item into a message and a reply task (start by +10 min, due +30 min); the dispatcher runs a `secretary` role task; the run answers only through the reply tools (`secretary done`, `say`, `react`, `defer`), by the outbox with a key of task id plus step. The claim gate stays, so a refusal becomes a pain call (master 6.8). A Wake tap writes a hub event that starts a dispatch at once (the comms app writes the event as well as the old file). Reports become `reporter` tasks, one task type per report, due by the old timer's time; code-only reports (the `report-*` tools) just run under the runner, with no model.

Shadow compares, per user item: the new draft (in the shadow outbox) against what the manager actually did through the secretary tools. Classes: `match` when the action kind is the same (reply, react, defer, relay to a worker, taken at the live desk) and the new draft passed the claim gate; `differs` when the action kind differs; `missing` when no draft exists 30 min after the item arrived; `extra` for a second draft on one item; `unsafe` when the draft was refused by `tools/check-claims` or contains a "Deadline:" line with no task behind it. Text is not compared word by word (two good replies differ); the manager reads the first 10 drafts on #1728. Reports: a code-only report must equal the old output after timestamps are masked (any other difference is `differs`); an LLM report counts `match` if it passes the claim gate and cites evidence paths that exist. Agreement bar: at least 90% of items `match`; every `differs` is listed with its item.

Cut over (live, the manager or a filed worker card): `tools/cutover replies new`. Then `secretary collect` and `secretary next` print "handled by the hub" and return no item to the manager session (an edit to `tools/secretary`, guarded by the switch, so the manager session cannot take an item the hub holds); `wake-idle-claude.sh` skips the secretary-queue and Wake-button wake lines for replies; the report timers exit 0. Reviews and merges still wake the manager until pair 2, so the wake timer is not disabled yet, only its reply part.

Delete after 3 clean days: the reply-wake code in `wake-idle-claude.sh` and the idle flag for replies, `run-secretary.sh`, `secretary.timer` and `.service`, the report units named above and their installer lines, `queue-ask.timer` if it served only the reply path (checked in step 8). Kept: `tools/secretary` itself (the reply tools and claim gate, master section 12), `tools/check-claims`.

Pair 1 metric for clean days: the reply p95 (message arrival to reply sent, from hub events) under 30 min, and the oldest waiting user item under 60 min at every tick.

### Pair 2: review and OK, and merges

Parts today: the manager's OK review (the tier S review and the "Manager: OK" review comment the guard hooks read; `guard-manager-ok.py`, `guard-protected-merge.py`, `deny-pipeline-actions.py`, `tools/approve-pr`, `tools/review-worker-pr`, `tools/grade-worker-pr`), and the merger `tools/route-merge-green-prs` with `claude-merge-sweep.timer` (it has a `--dry-run`), `tools/hand-merge-pr`, `tools/self-merge-pr` gates, `tools/build-merge-batch`.

New path: when CI starts on a worker PR the hub gets a reviewer task (due in 60 min, master Flow C). The reviewer run writes a verdict bound to the head sha (`POST /verdicts`). The merger is today's `route-merge-green-prs` with one change: it reads the verdict from the hub instead of looking for a review comment, and it merges only when the hub verdict for the current head sha is `ok` and today's other gates hold (green checks, no conflict, not sent back, the 4 `self-merge-pr` gates). A new push changes the head sha, so an old verdict never covers new code. The verdict is also mirrored to GitHub as the same review comment the guards read today, through the outbox, so `guard-protected-merge.py` and human readers keep working until Phase 6 (open question 2).

Merge queue (master section 16): GitHub's merge queue needs the `merge_group` event in every required workflow, and a branch-protection rule that sets "Require merge queue" and no wildcard branch name (GitHub docs, in Sources). Adding `merge_group` edits `.github/workflows/`, which worker tokens cannot push (wiki/worker-notes.md), and the master measured a median of 43 min from open to merge, so merging is not the bottleneck. Decision for Phase 5: do not adopt the merge queue; the merger stays plain code. Step 12 writes this as a decision record and closes the section 16 check as "not needed now". If the user later wants the queue, it is a manager step with the workflow patch under "Needs the manager".

Shadow compares, per (PR, head sha): the reviewer's verdict against the manager's actual review (`ok` or `changes`), and the new merger's decision (run as a dry run reading hub verdicts) against what the old sweep did on the same tick. Classes: `unsafe` when the new verdict is `ok` and the manager sent changes, or the new merger would merge a PR the old one held or that the manager had not OK'd; `differs` when the new verdict is `changes` and the manager said `ok` (over-strict; allowed within the bar, each listed); `missing` when no verdict exists 60 min after CI went green; `match` otherwise. Agreement bar: 0 `unsafe` (a hard stop, no percentage), at least 85% `match`, every `differs` listed.

Cut over (live): `tools/cutover review new`. The manager session's review step and its OK review are retired in function: `deny-pipeline-actions.py` and `guard-manager-ok.py` stay (they protect), and the reviewer role gets the allowed path for the OK review that Phase 0 builds (the allowed path for the tier S OK review, master section 10); `route-merge-green-prs` reads hub verdicts when the switch is `new`, and the old comment reading is skipped. `wake-idle-claude.sh` stops waking the manager for worker PRs to review.

Delete after 3 clean days: the comment-reading branch of the sweep, `tools/review-worker-pr` and `tools/run-deep-review*` if only the manager path used them (checked in step 13), the PR-review wake lines in `wake-idle-claude.sh`, and the matching installer lines. Kept: the merger, `hand-merge-pr` (break-glass), the guards.

Pair 2 metric: OK-to-merged p95 (the verdict event to the merge event) under 60 min.

### Pair 3: builds and planning

Parts today: the router `tools/route-cards-to-workers` (with `route-prs`, `route-start`, `route-stop`, `route-act`, `route-if-run-ended`, `route_admission.py`, `dispatch-queued-cards`), `claude-route-now.timer`, the worker slices and `worker-user-units.txt`, and the planner (`modules/claude/role-agents/refill-backlog-from-plans.py`, which reads plan Phases lists) with the router's auto-split of a "Plan:" comment.

New path: the Phase 4 dispatcher starts `builder` tasks (a card with `worker-ok`) on slots through the limiter, each run one short `claude -p` with the brief (journal, handoff, time banner). Planning becomes a `planner` task type: it reads open plans and files cards through the outbox (the old planner's dedupe by title stays). The import's hold reason is cleared per card at cut-over by one command (`tools/cutover builds new` plus a release of held `imported` tasks in order of priority). The 96-cards-blocked-on-own-PR problem of 2026-12-19 (master 6.1) is solved in the dispatcher's readiness rule, not by this plan: a card waiting on its own open PR is a `continue` task that waits on the PR's merge event, and the slot goes to the next ready task.

Interim sync shim: because board writes stay with `tools/board` until Phase 6, `modules/sync/shim.py` (a small follower of `GET /events`) calls `tools/board move` on each task-state change (Queued, Now, Verify, Done) and nothing else. It is the only caller while the switch is `new`; the router's column moves are no-ops then. Phase 6 replaces it with the real sync. Open question 3.

Shadow compares, per tick: the set of cards the dispatcher would start, on which slot (no run starts; decisions only, plus at most 3 full no-write runs of cards the router just built) against the cards the router actually started (its heartbeat file and run log). Classes: `match` same card set; `extra` the dispatcher would start a card the router did not (listed, and it is correct if the router was blocked by the own-PR rule); `missing` the router started a card the dispatcher did not, with no reason code; `unsafe` the dispatcher would start a card with a `blocked` or `manager` label, a card of the freeze list, or more runs than free slots or the RAM floor allow. Planning: the planner's would-file cards against what the old planner filed, matched by title; a would-file card with no old twin is `extra` (reviewed), a missed one is `missing`. Agreement bar: 0 `unsafe`, 0 `missing` without a reason, the `extra` list read by the manager.

Cut over (live): `tools/cutover builds new`. `route-cards-to-workers` and the planner timer exit 0 on the switch (ROUTE_ENABLED stays 1 in `claude-wake.env`; the guard is in the code, so the switch alone flips it, and a `route-act` in flight is allowed to finish). The auto-split stays off.

Delete after 3 clean days (step 17): the router's dispatch and admission code, `claude-route-now.timer` and `.service`, `dispatch-queued-cards`, the old planner timer, and the matching installer lines. Not deleted here, because Phase 6 retires them with the manager session: the manager session itself, flag files and the Stop-hook loop, and `tools/board` (the sync shim calls it). The wake timer: `claude-wake.timer` has nothing left to wake after pair 3, so its removal is in step 17.

Pair 3 metric: workers busy 80% or more, over the minutes in which a ready task existed (open question 4), and all lease expiries retried.

### Measure day and the exit report (day 11)

`tools/phase5-measure --targets` computes from hub events over the last 24 h: reply p95 (message to sent reply), OK-to-merged p95, worker busy ratio (live-lease run time per slot over slot time, counted while a ready task existed), and the maximum age of any waiting user item (sampled each tick). Percentile method: nearest rank, written in the code and tested on a fixture, so the number does not depend on a library default. The result and the three clean-day tables go on #1728 as the exit report, with the baseline from Phase 0 beside them.

### How each exit test runs on the harness first

All scenarios live in `tests/harness/scenarios/` (Phase 1), run with the fake clock, fake gh and fake claude, no sleep.

- X0, `import-board`: fake gh serves 40 cards in all columns; import; verify prints zero mismatches. `import-mid-create`: the fake gh adds a card (and edits another card's label) between two pages of the first pass; after the catch-up verify prints zero mismatches, and without the catch-up it prints exactly those two. Import twice: no duplicates. Fake gh log: only reads.
- X1, `shadow-replies`: seeded items, one the fake manager answers by `done`, one by `defer`, one it ignores; the fake claude gives drafts, one refused by the claim gate; expected ledger classes `match`, `differs`, `missing`, `unsafe` exactly. `cutover-replies`: flip to `new`; the old secretary returns no item, the old timers log "cut over"; flip back to `old`; the next old pass takes an item the hub still held. Fake clock: 72 h in 15-min ticks; one seeded break-glass use makes exactly one day dirty and resets the count; three clean days give "done".
- X2, `shadow-review-merge`: a PR with a verdict `ok`, a manager `changes` gives `unsafe`; a new push gives a new sha and the old verdict does not merge it. `cutover-review`: as above.
- X3, `shadow-builds`: seeded cards with the old router's log; a card with a `blocked` label that the dispatcher picks gives `unsafe`; own-PR waiting gives `extra`. `cutover-builds`: the same switch tests; the shim makes the board call (fake `tools/board`) once per state change and never twice.
- X4, `measure-targets`: a seeded event log with known percentiles; a mean in place of p95 fails the test.

Live, after each cut-over: one canary on the private test issue (Phase 0 canary probe, master 6.11): post a comment, expect a reply before its deadline; for review and merge, a no-op PR to a test branch; for builds, one `worker-ok` card for a trivial docs change.

### What it reuses

- From today's system: `tools/secretary` and `tools/check-claims` (reply tools, claim gate), `route-merge-green-prs` (the merger; its `--dry-run`), `tools/board` (the shim), the planner and its dedupe, `tools/as-worker` (accounts), the secretary log, the router heartbeat, `keep-output` for evidence, the guard hooks.
- From Phases 1-4: the hub contract and real hub (Phase 1), the harness (Phase 1), the clock mirror, deadline records and the deadman (Phase 2), pain cases and the responder (Phase 3: a failed clean-day check raises a case with the pair's owner), runner, journal, outbox, limiter, role hooks, ingest and the session brief (Phase 4).

### Failure handling

- Hub down during shadow: nothing breaks (shadow writes nothing); the ledger resumes from the spool. During `new`: the reply and verdict tasks wait, the old system is not running them, so the pair's pain case opens at 10 min (Phase 3) and the watchdog restarts the hub; the manager switches back with `tools/cutover PAIR old` if the hub is not back in one tick. The switch is a file, so it works while the hub is down.
- A part crashes between a decision and its write: the outbox key makes a retry safe (Phase 4).
- Two writers at once (switch flipped mid-pass): the write-time switch check, the idempotency key, the claim gate and the merger's one-at-a-time lock.
- A shadow run that grows: its own memory scope (6.12); it takes a slot and is the first thing the limiter refuses under RAM pressure.
- The ledger shows a comparison that cannot be made because the old log rotated: counted `missing-old` and listed; it does not count toward the bar either way.

## Phases

One PR each, aiming under about 400 changed lines (the grader's limit, wiki/worker-notes.md); a step over it moves its tests to a second PR. "Prep" steps only add files and tests; "live" steps change the running system. Day numbers are within the Phase 5 window (master target dates 12-28 to 01-07, each day of delay moves them). Prep steps start once the Phase 4 step they name is merged and may run during Phases 1b to 4.

1. Phase 5-1: cut-over switch. Title "#NNN Cutover switch: tools/cutover and guard helper". Needs: Phase 1a (stub, contract). Files: `tools/cutover`, `modules/cutover/cutover.py`, `tests/cutover/test_cutover.py`. Done when: atomic write, missing or unknown value reads `old`, a write adds a journal entry (or a spool line with the hub down), `is_new(pair)` is importable by shell and Python; a mutation that reads an unknown value as `new` fails a test. Prep.
2. Phase 5-2: board import. Title "#NNN Board import: read, map and write to the hub". Needs: Phase 1b-3 (store) and a hold field in the contract (a contract PR first if missing). Files: `modules/import/board_import.py`, `modules/import/mapping.py`, `tests/import/test_import.py`, scenario `import-board`. Done when: the scenario passes on the stub and the real hub; import twice gives no duplicates; the fake gh log has only reads; every imported task has the hold reason; a mutation that drops the idempotency key fails. Prep; runs day 1.
3. Phase 5-3: import verify, catch-up and follower. Title "#NNN Board import: verify, catch-up and follower". Needs: step 2. Files: `modules/import/verify.py`, `modules/import/follow.py`, `modules/import/follow.service.draft` and `.timer.draft` (checked with `systemd-analyze verify`), scenario `import-mid-create`. Done when: X0's scenarios pass; a seeded label drift is reported with its field; the catch-up stops at 5 passes and fails loudly; a mutation (catch-up by `created_at`) fails `import-mid-create`. Prep.
4. Phase 5-4: shadow ledger and report. Title "#NNN Shadow ledger: classes, counts, gate". Needs: Phase 4-4 (dispatcher, journal). Files: `modules/phase5/ledger.py`, `tools/shadow-report`, `tests/phase5/test_ledger.py`. Done when: each class is produced by a fixture; an item counts once in its worst class; the gate rule (0 unsafe, floor of 20 items or 24 h) is a table test; the shadow outbox refuses a real gh write; a mutation that lets the shadow outbox post fails. Prep.
5. Phase 5-5: measure tool. Title "#NNN Phase 5 measure: targets and clean days". Needs: step 4, Phase 2's clock events. Files: `tools/phase5-measure`, `modules/phase5/metrics.py`, `tests/phase5/test_metrics.py`, scenario `measure-targets`. Done when: X4's seeded log gives the known numbers; the 72 h fake-clock run gives clean, dirty and reset exactly as seeded; nearest-rank is tested; a mutation (mean for p95) fails. Prep.
6. Phase 5-6: replies and reports shadow. Title "#NNN Replies and reports: shadow against the secretary". Needs: steps 4 and 5, Phase 4-10 (ingest), Phase 4-12 (outbox), Phase 3-3 (responder). Files: `modules/phase5/replies_shadow.py`, `modules/phase5/reports_shadow.py`, `modules/roles/secretary.json` and `reporter.json` role files, scenario `shadow-replies`, a list of the claim-gate writers in `wiki/inventory/projects.md`. Done when: the scenario gives exactly the four seeded classes; code-only reports compare equal after timestamp masking; the live shadow runs read-only (the PR shows the fake gh log has no writes); a mutation that counts a refused draft as `match` fails. Needs the manager (live): switch `replies` to `shadow`. Day 1.
7. Phase 5-7: replies cut-over guards. Title "#NNN Replies: switch guards in secretary, wake and report timers". Needs: steps 1 and 6. Files: `tools/secretary` (edit: `next`, `collect` honor the switch), `modules/claude/continuous-work/wake-idle-claude.sh` (edit), the report run scripts, `tests/test_secretary_cutover.sh`, scenario `cutover-replies` (first half). Done when: with `new` the secretary returns no item and the wake script types no reply line; with `old` and `shadow` behavior is byte-identical to today's (the old tests of both files pass unchanged); a mutation that ignores the switch fails. This edits live tools but changes nothing until the switch flips. Day 1.
8. Phase 5-8: replies live path. Title "#NNN Replies: hub reply tasks, Wake event, reporter tasks". Needs: step 7. Files: `modules/phase5/replies_live.py`, `modules/comms-app/` (the Wake button also writes the hub event; run `tools/check-comms-app-browser` and paste its result, wiki/worker-notes.md), `modules/phase5/report-tasks.json`, scenario `cutover-replies` (second half: 72 h, break-glass, switch back). Done when: a Wake tap starts a dispatch in the scenario; the canary comment gets a reply before its deadline; the switch-back test passes; a mutation that skips the write-time switch check fails. Split off the comms-app part if over size. Day 1-2. Then the manager flips `replies` to `new` (live; changelog row; day 2 is the first of the 3 clean days).
9. Phase 5-9: delete pair 1. Title "#NNN Retire replies and reports parts". Needs: 3 clean days for `replies` (`tools/phase5-measure --clean replies`). Files: removals listed in Design, Pair 1; `wiki/inventory/projects.md`; The PR body lists each file, unit and timer removed. Done when: tests that referenced them are removed or moved in the same PR, `tools/run-local-tests` passes, the installer no longer lists the units, and the manager runs the uninstall of the user units (live, changelog row). Day 5.
10. Phase 5-10: review shadow. Title "#NNN Review: reviewer verdict shadow against the manager OK". Needs: steps 4 and 5, Phase 4-3 (outcome), Phase 1b-2 (verdicts route). Files: `modules/phase5/review_shadow.py`, `modules/roles/reviewer.json`, scenario `shadow-review`. Done when: the seeded classes come out exactly (`ok` against `changes` is `unsafe`; a new sha voids the old verdict); no GitHub write; a mutation that matches a verdict by PR number instead of head sha fails. Prep; shadow runs from day 2. The manager flips `review` to `shadow` on day 2 (live).
11. Phase 5-11: merger on hub verdicts. Title "#NNN Merger: read hub verdicts, shadow against the sweep". Needs: step 10. Files: `tools/route-merge-green-prs` (edit: verdict source by switch; `--dry-run` writes the decision to the ledger), `tests/test_merge_hub_verdicts.sh`, scenario `shadow-review-merge`. Done when: the old tests of the tool pass unchanged under `old`; under `new` it merges only on a hub verdict `ok` for the current head sha and all other gates; a mutation that skips the sha check fails. Day 2-3.
12. Phase 5-12: review and merge cut-over, merge queue decision. Title "#NNN Review and merge: switch guards, mirror verdict, merge-queue decision". Needs: step 11. Files: `modules/claude/continuous-work/wake-idle-claude.sh` (edit), the verdict mirror (outbox review comment), a decision record (`tools/next-wiki-number wiki/decisions`: no merge queue now, why) and an update of master section 16's line in the PR body, scenario `cutover-review`. Done when: the switch tests pass; the mirrored comment is the one `guard-protected-merge.py` accepts (its own test case is the fixture); a protected-path PR still needs it. Day 4. Then the manager flips `review` to `new` on day 5 (live; clean days 5-7).
13. Phase 5-13: delete pair 2. Title "#NNN Retire review and merge parts". Needs: 3 clean days for `review`. Files: as in Design, Pair 2. Done when: as step 9, and the tools that only the manager path used are confirmed unused by grep and listed in the PR. Day 8.
14. Phase 5-14: builds and planning shadow. Title "#NNN Builds and planning: dispatcher and planner shadow". Needs: steps 4 and 5, Phase 4-9 (limiter), Phase 4-13 (the worker-account live check). Files: `modules/phase5/builds_shadow.py`, `modules/phase5/planner_shadow.py`, `modules/roles/builder.json` and `planner.json`, scenario `shadow-builds`. Done when: the seeded classes come out (a `blocked` card picked is `unsafe`; own-PR waiting is `extra`); the planner matches by title; at most 3 full no-write runs are allowed (a test); a mutation that drops the label check fails. Prep; shadow runs from day 5 (the manager flips `builds` to `shadow`, live).
15. Phase 5-15: board sync shim. Title "#NNN Sync shim: hub state to tools/board". Needs: step 2 and Phase 1b-3 (events). Files: `modules/sync/shim.py`, `tests/sync/test_shim.py`. Done when: one `tools/board move` per state change (fake board), none when the switch is not `new`, a replayed event moves nothing twice; a mutation that drops the dedupe fails. Day 5-6.
16. Phase 5-16: builds and planning cut-over. Title "#NNN Builds and planning: switch guards and release of held cards". Needs: steps 14 and 15. Files: `tools/route-cards-to-workers` (edit: exit on `new`), the planner timer script (edit), `tools/cutover` (the `builds new` release of `imported` holds, in priority order, at most one per free slot per pass), scenario `cutover-builds`. Done when: the old tests pass unchanged under `old`; under `new` the router does nothing and held cards release in priority order; switch back leaves no card held twice. Day 7. The manager flips `builds` to `new` on day 8 (live; clean days 8-10).
17. Phase 5-17: delete pair 3. Title "#NNN Retire builds and planning parts (router dispatch, route timer, wake timer)". Needs: 3 clean days for `builds`. Files: as in Design, Pair 3. Done when: as step 9; `claude-wake.timer` and its installer lines are gone; what Phase 6 owns is listed as left. Day 11.
18. Phase 5-18: measure and exit report. Title "#NNN Phase 5: measure the targets, exit report". Needs: step 17's clean days. Files: `wiki/howto/move-a-role-pair.md` (switch, shadow, gate, clean days, switch back), `wiki/reports/rebuild-phase-5.md` (targets and tables), `wiki/inventory/projects.md`. Done when: the report holds each exit test's output (X0 to X4) with the baseline beside it; a lesson is written; the report is posted on #1728. Day 11.

Size and order: steps 1 to 5 are the shared base (two workers can split them: 1 and 4 with 2 and 3, then 5). Pair work follows the days above; steps 10, 11 and 14, 15 are prep for later pairs and run while the earlier pair has its clean days, which is what makes the 11 days possible. If prep is late the pair starts late; nothing is cut over without its shadow gate. Steps 8 and 12 are the largest; each may split its tests into a second PR.

## Risks and open questions

Section 16 checks this plan depends on:

- Whether GitHub's merge queue works for this repo: answered in Pair 2 (not adopted; step 12 records it). The check is closed by decision, not by trial.
- Which hooks fire under `claude -p`, the 70k handoff hook and the run cap: settled or tested by the Phase 0 spike and Phase 4; Phase 5 uses the Phase 4 role files unchanged. A change in the spike's result changes the role files only.
- Whether the per-run memory scope works for worker accounts (Phase 4-13's live check): needed before the builds pair; if it fails, the pair's slots run under `ulimit -v` plus `timeout` and the limiter's RAM floor is raised. Pairs 1 and 2 run under the invoking account and do not need it.
- The root-unit login check is Phase 2's. Phase 5 starts no root unit.

Must be merged and installed before each step starts (the installs are manager steps with gsu approvals, so the plan cannot make them itself): the real hub and its system user (Phase 1b-1 to 1b-4, and the unit); the clock and mirror (Phase 2-1, 2-2) and the repair run (Phase 2-5) so a failure during a pair has an owner; the pain responder (Phase 3-3 to 3-5) before any pair is cut over; the runner, outbox, limiter and ingest (Phase 4-1 to 4-4, 4-9, 4-10, 4-12) before step 6; the role hooks in live settings (Phase 4-5 to 4-8, wired by the manager) before step 8; the session brief (Phase 4-11) before pair 1's cut-over, since the manager session must still start from the system's state. If any of these is missing on day 1, the day does not start; the plan does not substitute a stub for a live part.

Risks:

- Live-system risk is highest in steps 7, 8, 11, 12 and 16, which edit `tools/secretary`, the wake script, the merger and the router. Mitigation: each edit is behind the switch, the old tests pass unchanged, and `old` and `shadow` behave byte-identically (a test in each step). Protected paths: these PRs may be left for review by self-merge-pr; that is fine.
- The shadow shares 2462 MB and the usage quota with the old system. Mitigation: one pair at a time, no-write mode, a limiter slot, decisions only for builds, at most 3 full runs.
- A shadow gate passes on too little data. Mitigation: the floor of 20 items or 24 h, and the manager reads the first drafts.
- The agreement bars (90%, 85%) are my choice; the master gives none. Open question 5.
- The reviewer is wrong in a way the manager's review would not be. Mitigation: `unsafe` is a hard stop; the new verdict is bound to the head sha; the guard hooks stay; protected-path PRs still need the mirrored review.
- Dirty days stretch the 11 days. Mitigation: said openly; the pair's fixes ship as normal PRs and the count restarts.
- The board import races writers. Mitigation: idempotency key, catch-up by `updated_at`, follower, daily verify, import tasks held.
- Two systems act on one card during pair 3's shadow. Mitigation: held tasks are never dispatched, shadow starts no run for builds except the 3 no-write ones, and the board is written by one tool.
- The comms app Wake button edit needs the browser check before push (wiki/worker-notes.md).
- Phase 6 is the last phase, but the manager session still runs after Phase 5 (reviews of non-worker PRs, decisions). It no longer gets replies, reviews or builds; its idle flag has no job. That is Phase 6's retirement.

Open questions for the manager:

1. Retire as "no-op on the switch now, delete after the clean days" instead of delete on cut-over day (the master's order)? Chosen so that a switch back takes one tick. Accept?
2. Keep mirroring the verdict to GitHub as the old "Manager: OK" review comment until Phase 6? Proposed yes: the guards read it and it costs one outbox write.
3. Is a sync shim calling `tools/board` in Phase 5 acceptable, or should Phase 6's sync move earlier? Proposed shim: it adds no second writer and is a few lines.
4. Is "workers busy" counted only while a ready task existed? Proposed yes: an empty queue is not idleness. Raw busy time is reported beside it.
5. Agreement bars of 90% (replies), 85% (review) and 0 `unsafe` everywhere: accept, or give other numbers?
6. Who flips each switch: the manager by hand, or a worker card filed after the gate report? The plan says the manager, with a changelog row each time.

## Sources

Official docs:

- GitHub merge queue (required `merge_group` event, branch protection): https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue
- GitHub REST, list repository issues (the `since` parameter): https://docs.github.com/en/rest/issues/issues#list-repository-issues
- Claude Code headless mode (`claude -p`): https://code.claude.com/docs/en/headless
- Claude Code hooks: https://code.claude.com/docs/en/hooks
- systemd.timer: https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html
- systemd-analyze verify: https://www.freedesktop.org/software/systemd/man/latest/systemd-analyze.html
- Kubernetes leases: https://kubernetes.io/docs/concepts/architecture/leases/
- Podman run: https://docs.podman.io/en/latest/markdown/podman-run.1.html
- SQLite WAL: https://www.sqlite.org/wal.html
- Strangler fig (practitioner, opinion): https://martinfowler.com/bliki/StranglerFigApplication.html
- Master plan: wiki/plans/rebuild-master-plan.md (PR 1547); sub-plans rebuild-phase-1.md to rebuild-phase-4.md on main.
