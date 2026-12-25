# Plan: rebuild Phase 6 (board as a projection, retire the old system) (#1813)
<!-- Index: Rebuild Phase 6 sub-plan || draft, sync as the only board writer, status page, retire order; part of #1728 -->
Topics: board-and-github workers testing

Status: accepted on #1728 (by 2026-12-22, the date of its exit report), and only after Phase 5's last pair has 3 clean days. Built: retire steps file, timer marks, exit report ../reports/rebuild-phase-6.md (#1879, #1910, #1951). Partly: X1 to X5 pass on the harness only; the live run is left. Waiting on: Phase 5's clean days, then the manager's live run.

Sub-plan for Phase 6 of wiki/plans/rebuild-master-plan.md (plain text: that plan may not be on main yet). It follows sections 6.10, 10, 11, 12, 13 and 15. Part of #1728. Siblings: [Phase 5](rebuild-phase-5.md) (roles move; it leaves the sync shim, `tools/board`, the manager session, flag files and task-line files for this phase), [Phase 7](rebuild-phase-7.md) (VPS restore, which must carry the sync state).

## Scope and exit (from the master plan, verbatim)

> 6.10: Sync is the only writer of board columns and labels: it projects hub state onto the board (Phase 6). One status page in the comms app, built from the hub: tasks, deadlines, cases, slots. Timers fold from 54 to about 10.
>
> 13: The manager session and its Stop-hook loop (Phase 6). Most of the 54 timers (Phase 6). The router and task-line files (Phases 5 and 6).
>
> Phase 6, board as a projection; retire the old system (2 days). Retire the manager session, flag files, wake timer, router, task-line files and most timers. Exit: one writer per field (audited), about 10 timers, no long-running claude, all scenarios green.

Exit tests: X1 one writer per field (audited). X2 about 10 timers. X3 no long-running claude. X4 all scenarios green. Plus, from 6.10: X5 the status page.

## Design

### Principles

- Strangler (master 11): same four moves as Phase 5 (shadow, switch, retire, clean days), one switch, old behavior one flag away until the last step. Break-glass stays until step 9.
- Build steps add files and tests and touch nothing live. Steps marked "live" change the running system and are manager steps (gsu runs); each gets a row in the private server changelog.
- Retire in order of what depends on what: writers first (board), then the things that wake or feed the manager session, then the session, then the timers. Never delete a part before its replacement has had a clean day.

### 1. Sync: the only writer of board columns and labels

`modules/sync/sync.py` grows from the Phase 5 shim (`modules/sync/shim.py`, which only calls `tools/board move`). It follows `GET /events` and projects hub state: column from task state, labels from task flags (`blocked`, `manager`, `verify`, priority), PR link from the task record. It is idempotent: it reads the card, computes the wanted columns and labels, writes only the difference. A failed write is retried next pass; the hub is never changed by sync (one direction: hub to board).

Ownership table (the audit input), one row per board field: column, labels, assignee, title, body, comments, PR link. Columns and labels: sync only. Title and body: the human or the ingest role at card creation, never after. Comments: reply tools (`tools/secretary say` stays; it writes comments, not columns). A field with two writers in the table is a defect to fix before the cut-over.

Switch: `$STATE/cutover/board` (`old`, `shadow`, `new`; same rules as Phase 5: missing reads `old`). `tools/board` and `tools/doing` check it: on `new`, a column or label write exits 0 with a log line unless `BREAK_GLASS=1` (logged, makes the day dirty). So there is never a second writer by accident.

Shadow: sync computes the writes and records them without calling GitHub (the fake gh pattern from Phase 5); compared with what the old tools actually did per card per tick. Classes as in Phase 5 (`match`, `extra`, `missing`, `unsafe`). Gate: 0 `unsafe`, 0 unexplained `missing`.

### 2. The audit: one writer per field

`tools/audit-board-writers` greps the tree for every call that writes a column or label (`tools/board`, `gh issue edit --add-label/--remove-label`, `gh project item-edit`, `tools/board_repo.py` writers, and label or column writes in `tools/doing`, `tools/route-cards-to-workers` and `tools/secretary`) and checks each against an allow-list (sync, the break-glass script, ingest at creation). A runtime half: sync records each write with the caller; the board follower compares board changes (by the GitHub events API actor and time) with sync's log. A change with no matching sync write is a `rogue` write. Exit X1 = static audit clean and 0 `rogue` writes over the clean day.

### 3. Status page

One page in the comms app (`modules/comms-app/`), built from a hub read route (`GET /status`, added to the contract first: the Phase 1 rule): tasks by state, deadlines due in 24 h, open pain cases with owner, worker slots (busy/free), the sync lag and the last tick time. Reads the local mirror when the hub is down and says so with its write time (Phase 2 mirror). Phone width, no tables wider than 38 columns (wiki/ux-principles.md; read it before building). Read-only: it never writes.

### 4. Retire order (the order is the design)

1. Board writers: switch `board` to `new` (sync only). Retire: column and label moves in `tools/board`, the follower's reverse import (X: board is no longer a source).
2. Task-line files: the per-task status lines (`tools/doing`, the writer timer `task-line-writer.timer`) are replaced by a hub task note; `tools/doing` keeps its CLI and writes a hub note. Old files stop being read, then deleted after a clean day.
3. Router: `claude-route-now.timer`/`.service` and the dispatch code (Phase 5 pair 3 made them no-ops; Phase 5 step 17 deletes the timer and dispatch code; this step deletes whatever it left (check first), and the router's remaining non-dispatch jobs move to the merger or are dropped with a decision record).
4. Flag files: the idle flag and `wake-request` writers and readers (named in step 7a's file list by grep of `modules/claude/continuous-work` and `tools/`), and `wake-idle-claude.sh`. The wake timer itself is deleted by Phase 5 step 17; here the manager step runs only if it is still present (`systemctl --user list-unit-files`).
5. Manager session: stop its Stop-hook loop (`keep-working-on-stop.py`), then the session. Its remaining jobs get an owner first, in the table of step 5b (`wiki/howto/manager-jobs-owners.md`): non-worker PR review, decisions, filing cards, the #1728 Plan comments, the user-approval queue, sudo plans, the freeze list. A job with no owner blocks the stop. A person-only decision goes to the user as a pain case. Until step 9, the session can be started by hand (break-glass).
6. Timers: fold from the inventory (below) to about 10.
7. Break-glass: delete the last manual tools no role needs.

Break-glass path until the end: `BREAK_GLASS=1` on `tools/board`, `tools/secretary say`, `tools/hand-merge-pr`, `tools/approve-pr`, and a hand-started manager session (master 6.13 manual-session hook). Each use is logged and makes the clean day dirty. Step 9 removes only what 3 clean days showed unused.

### 5. Timers: from 54 to about 10

The count today is not stable (the repo holds 19 continuous-work timers; the live host holds more). Step 6 first measures: `tools/inventory-timers` lists every user and system timer with owner role, last run and "keep, fold, retire". Candidate keep set (about 10): clock (also runs deadlines), deadman ping, watchdog, hub backup/ship, merger (merge sweep), deploy-main, ci-health, gh-limit-alert, cleanups (archive-done and memory log folded into one), weekly report. Sync, dispatcher and runner are services or run from the clock tick, not timers.

Community advice (opinion, not docs; Reddit: the reader returned nothing, so no Reddit thread is cited; the rule below is unchanged by it): systemd-devel and distro docs favor one timer with several `OnCalendar=` lines, or one timer starting several services, over many near-identical timers; keep separate timers only where accuracy, dependencies or failure tracking differ ([systemd-devel thread](https://lists.freedesktop.org/archives/systemd-devel/2024-July/050510.html), [SUSE timers guide](https://documentation.suse.com/sles/16.1/html/SLES-systemd-timers/)). A Git list post warns random delay does not stop overlap; use one lock per fold ([git list](https://public-inbox.org/git/ZgFtorXnGPm45oO0@framework/)). Our rule: fold only jobs of the same owner and cadence; keep `OnFailure=` pain on each.

Strangler advice (opinion): keep the switch in one routing layer so rollback is a flag, run parallel before cutover, and retire the old part only after the new is validated ([Microsoft strangler fig](https://learn.microsoft.com/azure/architecture/patterns/strangler-fig), [Unleash](https://docs.getunleash.io/guides/feature-flags-for-migrations)). Caveat from the same search: writes made after cutover exist only in the new system, so a rollback needs a reverse sync ([PM Workspace Kit](https://hanfour.github.io/pm-workspace-kit/docs/concepts/strangler-fig)). Here that is cheap: the board is a projection, so a rollback means re-importing board state with the Phase 5 import (`modules/ingest`, once Phase 5 builds it; step 2 checks it exists), and the plan keeps that tool until step 9.

### What it reuses

Phase 5 cut-over switch (`modules/cutover`, `tools/cutover`), shadow ledger (`modules/phase5/ledger.py`), the sync shim, the import verifier, the harness (`tests/harness/run-scenario`), the clock and deadman, the Phase 7 backup (sync state lives in the cutover state dir and must be in it).

## How each exit test runs

All on the harness first (`tests/harness/run-scenario NAME`, fake clock, fake gh; no sleep), then live.

- X1 one writer per field: `tests/sync/test_audit.py` runs `tools/audit-board-writers` on the tree (clean) and on a tree with a planted `gh issue edit --add-label` (fails). Scenario `board-one-writer`: runs a card through all states with the switch `new`, fake gh records every write with its caller; asserts every write is sync's, and that `tools/board move` called without `BREAK_GLASS` writes nothing. Mutation: let `tools/board` ignore the switch; the scenario fails.
- X2 about 10 timers: `tests/test_timer_count.sh` counts the `*.timer` files the installers (`install-continuous-work.sh`, `install-worker-user-units.sh`) and the system-unit lists install, user and system together (master 8), and fails over 12 (target 10, 2 spare); plus a live check (`systemctl --user list-timers`, `systemctl list-timers`) after the manager steps. Mutation: add an 11th and 13th timer file; the test fails at 13.
- X3 no long-running claude: scenario `no-long-claude`: after the retire, runs a day of fake ticks and asserts no `claude` process lives past the run cap (30 min, Phase 2) and none exists between runs. Live: a check script (`tools/check-no-long-claude`) lists `claude` processes older than 35 min; exit 0 on none. Mutation: leave the Stop-hook loop installed; the scenario sees a process past the cap.
- X1 to X5 live: step 10 runs all five checks on the real host once the retire is done and writes the exit report.
- X4 all scenarios green: `tests/harness/run-all-scenarios` (one line per scenario, exit 1 on any red) on the final tree; the exit report quotes the count. Mutation: break one old scenario's expected value; the run goes red.
- X5 status page: `modules/comms-app/tests` case: seed the hub stub with 2 tasks, 1 deadline, 1 case, 5 slots, a sync lag and a last tick time; the page shows each; with the hub stopped it shows the mirror and its age. Plus `tools/check-comms-app-browser` (worker-notes rule, #670).
- Retire checks, per retired part: a scenario that the old unit file and the old code path are gone and that the switch `old` is not needed (the break-glass tools still work with `BREAK_GLASS=1` until step 9).

## Phases

Each step is one PR under about 400 changed lines and one 60-min run. Commit and push after each passing test.

1. Contract: status route and board-field table. Title "#NNN Hub contract: GET /status and board field owners". Needs merged: Phase 1 contract. Files: `modules/hub/contract/hub-api.json`, `modules/hub/stub/`, `wiki/howto/board-field-owners.md`, contract test. Done when: the stub and real hub pass the contract test for `/status`; the owner table has one writer per field.
2. Sync core. Title "#NNN Sync: project hub state to board columns and labels". Needs merged: 1, Phase 5 step 15 (shim). Files: `modules/sync/sync.py`, `modules/sync/README.md`, `tests/sync/test_sync.py`. Done when: idempotent writes, retry on failure, only-diff writes, replay gives no writes; mutation (write without diffing) fails the test.
3a. Board switch. Title "#NNN Board switch: BREAK_GLASS guard in tools/board and tools/doing". Needs merged: 2. Files: `tools/board`, `tools/doing`, `modules/cutover` (a `board` pair), `tests/sync/test_board_switch.py`. Done when: on `new` a column or label write exits 0 and logs; `BREAK_GLASS=1` writes and logs; the mutation (ignore the switch) fails.
3b. Sync shadow. Title "#NNN Sync: shadow compare and scenario board-one-writer". Needs merged: 2, 3a. Files: `modules/sync/shadow.py`, `tests/harness/scenarios/board-one-writer/`, `tests/sync/test_shadow.py`. Done when: the X1 scenario passes with its mutation; shadow classes match the Phase 5 ledger format.
4. Audit tool. Title "#NNN Audit: tools/audit-board-writers". Needs merged: 1. Files: `tools/audit-board-writers`, `tests/sync/test_audit.py`. Done when: X1 static half passes, a planted writer fails, the runtime `rogue` compare is covered by a unit test.
5a. Status page. Title "#NNN Comms app: status page from the hub". Needs merged: 1. Files: `modules/comms-app/` status route and view, its tests. Done when: X5 passes (lag and tick time shown); browser check output in the PR; ux-principles read first.
5b. Manager jobs and owners. Title "#NNN Phase 6: who takes over each manager-session job". Needs merged: Phase 5 done. Files: `wiki/howto/manager-jobs-owners.md`, a decision record (`tools/next-wiki-number wiki/decisions`). Done when: every job of the manager session (list above, from its prompts and hooks) has an owner role or a pain-case route and a test or scenario that names it; the manager confirms on #1728. Prerequisite of manager step 5.
6a. Timer inventory. Title "#NNN Timers: tools/inventory-timers and the count test". Needs merged: Phase 5 step 17. Files: `tools/inventory-timers`, `tests/test_timer_count.sh`. Done when: every timer is marked keep, fold or retire with owner; X2 passes on the target set; the mutation fails.
6b. Timer fold. Title "#NNN Timers: fold same-owner timers (OnCalendar lists, one service each)". Needs merged: 6a. Files: the folded unit files and installer lines. Done when: X2 passes on the real installers; each folded unit keeps `OnFailure=` pain; one lock per fold.
7a. Retire no-ops. Title "#NNN Phase 6: switch-guarded no-ops (task-line, flags)". Needs merged: 3a, 5b. Files: `task-line-writer` script, flag-file writers and readers, tests. Done when: with the switch `new` each exits 0 and writes nothing; `old` restores them.
7b. No long claude. Title "#NNN Phase 6: scenario no-long-claude and its check". Needs merged: 7a. Files: `tests/harness/scenarios/no-long-claude/`, `tools/check-no-long-claude`. Done when: X3 passes with its mutation.
7c. Run all. Title "#NNN Harness: run-all-scenarios". Needs merged: 7b. Files: `tests/harness/run-all-scenarios`, its test. Done when: X4 passes and its mutation goes red.
8. Manager how-to. Title "#NNN Phase 6: install and retire how-to". Needs merged: 3a-7c. Files: `wiki/howto/retire-old-system.md`. Done when: every command under "Needs the manager" is in it with its check and undo, and scripted ones pass `shellcheck`.
9. Delete after 3 clean days. Title "#NNN Retire old system code, tools/board writers and break-glass". Needs: 3 clean days with the board switch `new` and 0 rogue writes. Files: deleted unit files, scripts, the follower's reverse import, `tools/board` column and label writers (the open question below decides whether the file goes), installer lines. Done when: X2 holds, X4 green after the delete.
10. Exit report. Title "#NNN Phase 6: live exit checks X1 to X5". Needs merged: 9 and the manager steps. Files: `tests/live/phase6-exit.sh`, the report on #1728. Done when: the script runs all five checks on the host and its output is on the card; a failure adds the manager label.

Order: 1, then 2/4/5a side by side; 3a, 3b after 2; 5b, 6a, 6b after Phase 5; 7a-7c after 3a and 5b; 8 then the manager steps; 9, 10 last. Two days is tight: the 3 clean days are not in the two (as in Phase 5); the plan's date slips by them.

## Needs the manager

Each is a gsu or live step; write a sudo plan first and a changelog row after. Names are placeholders to be confirmed by step 8's how-to.

1. Switch the board writer: `tools/cutover board shadow`, check the shadow report, then `tools/cutover board new`. Undo: `tools/cutover board old`.
2. After step 7a has merged, deploy-main installs the no-ops (check: the task-line files stop changing).
3. Only if still present after Phase 5 step 17: `systemctl --user disable --now claude-wake.timer`; undo: `systemctl --user enable --now claude-wake.timer`.
4. Only if still present: `systemctl --user disable --now claude-route-now.timer`.
5. Only after step 5b is confirmed on #1728. Stop the manager session and its Stop-hook loop, then run `tools/check-no-long-claude`: remove `keep-working-on-stop.py` from the Claude settings hooks, then end the session. Undo: restore the hook line and start a session.
6. Fold the timers: run the commands the `tools/inventory-timers --plan` output prints (disable the "retire" and "fold" units).
7. After 3 clean days, merge step 9 and run `deploy-main`; then `systemctl --user list-timers | wc -l` shows about 10 (plus header lines).

## Risks and open questions

- Two writers during the move: the guard is the switch in `tools/board`, so the old tool becomes a no-op rather than racing sync. Break-glass is logged.
- The manager session does more than the plan lists (decisions, non-worker PR review). Step 5b writes the list of its jobs with an owner each; the manager confirms it on #1728 before it stops.
- GitHub API rate limit: sync writes only diffs and caches the board read per tick; measure in shadow.
- Hub down: the board freezes at its last state (a projection), the status page reads the mirror. Not a failure of the old kind; the deadman tells.
- "About 10" is a target, not a hard number: X2 fails over 12.
- The date: Phase 6 follows Phase 5 (last day 01-07), so 01-08 at the earliest, plus the 3 clean days.
- Open: do we keep `tools/board` as the break-glass writer after step 9? Proposed no: `gh` by hand.

## Review findings (fresh subagent) and what was applied

A fresh subagent reviewed the first draft (12 findings). All applied:

1. X3 and X4 had no live run after the retire: added step 10 and a live line in the exit tests.
2. Manager-session jobs had no owner or card: added step 5b, a prerequisite of manager step 5.
3. Jobs with no owner (decisions, filing cards, Plan comments, approval queue, sudo plans, freeze list): listed in the retire order and step 5b.
4. Flag-file writers and readers were not named: step 7a, named by grep.
5. Wake timer was retired twice: now "only if still present".
6. Router retired twice: same, plus a check of what Phase 5 left.
7. Step 7 and step 3 were too big: split into 3a/3b and 7a/7b/7c.
8. Timer fold had no step: 6a (inventory) and 6b (fold); needs Phase 5 step 17.
9. Timer count rule undefined: X2 now counts installer-installed timer files, user and system.
10. `modules/ingest` may not exist yet: marked "once Phase 5 builds it".
11. Wrong path and missing writers in the audit: fixed to `tools/board_repo.py` plus `doing`, `route-cards-to-workers`, `secretary`.
12. Status lag and tick time untested, and `tools/board` retire undefined: X5 now seeds both; step 9 lists the writers and the open question decides the file.

## Sources

Official docs:

- systemd.timer: https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html
- Microsoft, strangler fig: https://learn.microsoft.com/azure/architecture/patterns/strangler-fig
- GitHub REST, issues and labels: https://docs.github.com/en/rest/issues/labels

Practitioner writing (opinion, web search 2026-12-21):

- systemd-devel, scheduling 3 periodic jobs: https://lists.freedesktop.org/archives/systemd-devel/2024-July/050510.html
- SUSE systemd timers: https://documentation.suse.com/sles/16.1/html/SLES-systemd-timers/
- Git list, timer overlap: https://public-inbox.org/git/ZgFtorXnGPm45oO0@framework/
- Unleash, flags for migrations: https://docs.getunleash.io/guides/feature-flags-for-migrations
- Strangler fig protocol notes: https://hanfour.github.io/pm-workspace-kit/docs/concepts/strangler-fig
