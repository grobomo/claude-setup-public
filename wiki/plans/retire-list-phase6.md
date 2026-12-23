# Retire list for Phase 6 step 9 (#1906)
<!-- Index: Retire list, Phase 6 step 9 || exact files to delete after 3 clean days, their readers, tests, installer lines; part of #1728 -->
Topics: board-and-github workers

Source: [rebuild-phase-6](rebuild-phase-6.md) sections 4 and 5 and step 9, [retire the old system](../howto/retire-old-system.md), and `tools/inventory-timers` on main (#1906, part of #1728). Read only: nothing is deleted by this page. All paths were checked on main with `git ls-files` and `git grep` (commands at the end).

Rule: a file goes only when its "readers" column is empty or lists only things that go in the same PR. Readers were found by `git grep -l NAME` outside `wiki/` and `*.md`.

## A. Can go in step 9 (readers go with it)

The task-line writer unit only. Its Python file is NOT here: see B.

- Unit files (in modules/claude/continuous-work/):
  - `task-line-writer.service`
  - `task-line-writer.timer`
- Its tests (same dir, `tests/`):
  - `test_task_line_writer_switch.sh`
  - `test_task_line_now_626.sh`
  - conf `tools/local-tests.d/task-line-switch-1728.conf`
  - conf `tools/local-tests.d/task-line-now-626.conf`
- Installer lines in `install-continuous-work.sh`:
  - header comment (line 33)
  - `task-line-writer` in both unit lists
  - the disable line and the `rm -f` line
- Edit, not delete: `tests/test_install_units.sh`, `modules/monitoring/health-checks/tests/test_unit_path_audit.sh`.

`recall-notes.py` answer (grep run now, output under Verification): it does not read the task-line files in `status/`. It imports the writer script (`load("write-task-line-from-transcript.py")`, line 88) and calls `steps()` to build a recall query from the transcript. So `recall-notes.py` is a code reader of the writer `.py`, not of its output. Stopping the timer is safe; deleting the `.py` needs `steps()` moved into `recall-notes.py` first (B).

## B. Still has a reader: cannot go yet

Rule: delete only when every reader goes in the same PR.

- `write-task-line-from-transcript.py` (the writer script):
  - `recall-notes.py` imports `steps()`: move it there first
  - `test_write_task_line.sh` and the two tests in A
  - the task-line files it writes (`status/`) are read by `require-task-line.py`, `record-claude-status.py`, `office-watchdog/check-office.py`, `remote-workers/worker-launch`, `tools/route-cards-to-workers`, `tools/secretary`, `hooks/lib/splitter.py`
  - they stop only when the hub task note replaces it (plan step 4.2)
- `require-task-line.py`:
  - `install-continuous-work.sh` hook line
  - `write-task-line-from-transcript.py`
  - `tools/board`, `tools/secretary`
  - `modules/hooks/lib/splitter.py`
  - 2 tests
- `mark-board-working.sh`:
  - `install-continuous-work.sh` (UserPromptSubmit hook)
  - `keep-working-on-stop.py`, `test_work_hooks.sh`
  - goes with the manager session (step 5)
- `keep-working-on-stop.py`:
  - `install-continuous-work.sh`
  - `remind-secretary-midturn.py`, `show-session-facts.sh`
  - `health-checks/run-health-checks.py`
  - `.github/protected-tier-p`
  - `tests/lib/board-parts/part2.sh`
  - manager step 5 removes the hook first
- `wake-idle-claude.sh` and the idle flag (`claude-idle`, `wake-request`):
  - `claude-wake.service`, `claude-route-now.service`
  - `start-claude-work.sh`, `show-session-facts.sh`
  - `remind-secretary-midturn.py`
  - `comms-app/serve-comms-app.py`, `comms-app/hub_wake.py`
  - `phase5/replies_live.py`
  - `health-checks/checks/check-status-now.sh`
  - `tools/check-queued-cards`
  - tests: `test_wake_replies_cutover.sh`, `test_wake_idle_claude.sh`, `test_watchdog_age.sh`
  - largest set: the Wake button still writes `wake-request`

Order: manager session stop (step 5) -> remove hook lines -> delete `keep-working-on-stop.py`, `mark-board-working.sh`, `require-task-line.py`, `wake-idle-claude.sh` and the writer `.py` with their readers in one PR. The comms app Wake route (`hub_wake.py`) needs its own card first: it is a live user feature.

## C. Old timers (inventory says retire or fold)

`tools/inventory-timers` on main: keep=12 unmarked=2; verdict counts keep 14, fold 16, retire 29 (output under Verification). Each timer is deleted with its `.service`, its name in the installer lists and the installer `rm -f` line.

- retire, continuous-work/: `claude-wake`, `claude-route-now`, `claude-work`
  - wake and route-now call `wake-idle-claude.sh`: B first
  - the plan says Phase 5 step 17 may have deleted them: re-check
- retire: `task-line-writer` (section A)
- fold into clock (one tick runs each; keep `OnFailure=`):
  - `claude-flow`, `queue-ask`, `secretary`
  - `sweep-needs-you`, `label-issue-types`
  - `finish-deploy-requests`, `deadline-tick`
  - `dry-run-reminder`, `manager-reminders`
- fold into watchdog: `run-health-checks` (`modules/monitoring/health-checks/`)
- retire: `check-manager-session` (`modules/monitoring/heartbeat/`, plus `install-heartbeat.sh`)
- retire: `brief-manager-pr` (`modules/review-agent/`)
- retire: `alarm-agent` (`modules/claude/alarm-agent/`, `wiki/plans/alarm-agent.md`)
- retire, per inventory column 3 (replaced by hub, on-demand app or cleanups):
  - `audit-manager-day`, `github-review`, `role-agent-planner`
  - `qa-notes`, `save-personal-configs`, `forward-browser-log`
  - `ux-walk`, `ux-walk-trigger`, `snap-live-app`
  - `render-private-wiki`, `social-secretary-today`
  - `archive-done-cards`, `log-memory-hogs`, `check-disk-usage`
  - `clean-claude-scratch`, `prune-podman-images`, `snapshot-disk-fill`

Folded by #1861 to #1864, #1889, #1890: those cards moved the jobs; this step deletes only the old unit files. Before each delete run `git grep -l NAME` and move any reader first. Retire timers with owner `manager-session` wait for manager step 5.

## D. Board writers: does `tools/board` go?

Answer: NO, the file stays; only the writers go.

Evidence (command and output in Verification, counts as of this edit): `tools/board` is 2475 lines and 232 files mention it. Calls by command, modules and tools, not tests: `add` 15, `move` 6, `cards-json` 5, `answered` 5, `next` 4, `list` 4, `archive-done` 4, `snapshot` 2, `runs` 2, `ensure` 2, then single calls of `uses`, `updates`, `tag`, `sync-now`, `sets`, `open`, `now`, `lint`, `ensure-agent`, `block`, `agent`, `adopt`. `add`, `next`, `list`, `cards-json`, `runs`, `lint` are not in `COLUMN_LABEL_WRITES` (`tools/board` line 2355), so sync does not replace them.

Delete in step 9 (the `COLUMN_LABEL_WRITES` set): `now`, `answered`, `sync-now`, `focus`, `agent`, `ensure-agent`, `adopt`, `move`, `qa-backfill`, `qa-close`, `verify`, `block`, `archive-done`, plus the `cutover.guard` call (line 2375) and `import cutover` (line 145). Each still has callers (for example `board move` in `modules/sync/shim.py`, `board sync-now` in `tools/doing`, `archive-done` in cleanups): move them to sync or `gh` first. `BREAK_GLASS` stays until the last callers are gone. `tools/doing` stays (CLI kept, plan 4.2); its `sync-now` call goes.

## E. Follower reverse import

`modules/ingest/follow.py` imports `HubError, call` from `modules/ingest/import_board.py` (line 21). That is the hub client, not a board-to-hub reverse write. The board-as-source part is the `follow` and `catchup` commands (board changes recorded as `board.update`). After switch `new` the board is a projection, so those commands go; readers: `follow.service.draft`, `follow.timer.draft` (drafts, no unit installed), `modules/sync/shim.py` (mentions it), `tests/ingest/test_import_board.py`, `tests/harness/scenarios/import-mid-create/`. `import_board.py` stays while Phase 5 import or the rollback path (plan: "a rollback means re-importing") is wanted. Decision for the manager: keep `import_board.py`, delete `follow` pass and the two `.draft` files.

## Verification

Run on main when edited (2026-12-22). Real output:

Path check: every backticked file name on this page is in `git ls-files`:

```
$ for p in <each backticked *.py *.sh *.service *.timer *.conf name>; do
>   git ls-files | grep -qE "(^|/)$(basename $p)$" && echo "OK $p" || echo "MISSING $p"; done | cut -d' ' -f1 | sort | uniq -c
     41 OK
```

(no MISSING line)

The `recall-notes.py` check:

```
$ git grep -n -iE "task-line|task_line|status/" -- '*recall-notes.py'
modules/claude/continuous-work/recall-notes.py:13:  write-task-line-from-transcript.py: Bash descriptions, base names,
modules/claude/continuous-work/recall-notes.py:88:    mod = load("write-task-line-from-transcript.py")
$ git grep -l "write-task-line-from-transcript" -- . ':!wiki' ':!*.md'
modules/claude/continuous-work/recall-notes.py
modules/claude/continuous-work/task-line-writer.service
modules/claude/continuous-work/tests/test_task_line_now_626.sh
modules/claude/continuous-work/tests/test_task_line_writer_switch.sh
modules/claude/continuous-work/tests/test_write_task_line.sh
tools/local-tests.d/task-line-switch-1728.conf
```

The `tools/board` counts (section D):

```
$ git grep -hoE "tools/board [a-z-]+" -- modules tools ':!*test*' ':!tests' | sort | uniq -c | sort -rn | head -10
     15 tools/board add
      6 tools/board move
      5 tools/board cards-json
      5 tools/board answered
      4 tools/board next
      4 tools/board list
      4 tools/board archive-done
      2 tools/board snapshot
      2 tools/board runs
      2 tools/board ensure
$ git grep -l "tools/board" | wc -l
232
$ wc -l tools/board
2475 tools/board
$ git grep -n "COLUMN_LABEL_WRITES" tools/board | head -2
tools/board:2355:COLUMN_LABEL_WRITES = {"now", "answered", "sync-now", "focus", "agent", "ensure-agent",
tools/board:2375:    if cmd in COLUMN_LABEL_WRITES and not cutover.guard("board", "tools/board", cmd):
```

Timers (section C):

```
$ tools/inventory-timers | tail -4
dry-run-reminder.timer	fold	clock	-
clean-own-tmp.timer	fold	cleanups	-
manager-reminders.timer	fold	clock	-
watchdog.timer	keep	watchdog	-
$ tools/inventory-timers 2>&1 >/dev/null | head -1   # summary is on stderr
keep=12 unmarked=2
$ tools/inventory-timers 2>/dev/null | cut -f2 | sort | uniq -c
      2 UNMARKED
     16 fold
     14 keep
     29 retire
```

Two timers are unmarked in the inventory today (`post-daily-briefing`, `planner-run`; new since the first draft): decide them in the step-9 PR.

## Open

- The comms app Wake button needs a replacement card.
- Re-run the greps right before the step-9 PR: the lists move.
