# Retire list for Phase 6 step 9 (#1906)
<!-- Index: Retire list, Phase 6 step 9 || exact files to delete after 3 clean days, their readers, tests, installer lines; part of #1728 -->
Topics: board-and-github workers

Source: [rebuild-phase-6](rebuild-phase-6.md) sections 4 and 5 and step 9, [retire the old system](../howto/retire-old-system.md), and `tools/inventory-timers` on main (#1906, part of #1728). Read only: nothing is deleted by this page. All paths were checked on main with `git ls-files` and `git grep` (commands at the end).

Rule: a file goes only when its "readers" column is empty or lists only things that go in the same PR. Readers were found by `git grep -l NAME` outside `wiki/` and `*.md`.

## A. Can go in step 9 (readers go with it)

| Thing | Path (modules/claude/continuous-work/ unless noted) |
|---|---|
| Task-line writer | `task-line-writer.service`, `.timer`, `write-task-line-from-transcript.py` |
| Its tests | `tests/test_write_task_line.sh`, `test_task_line_writer_switch.sh`, `test_task_line_now_626.sh`; conf `tools/local-tests.d/task-line-now-626.conf`, `task-line-switch-1728.conf` |
| Installer lines | `install-continuous-work.sh`: `task-line-writer` in both unit lists (lines 164, 196), the disable line (203), the `rm -f` line (204), header comment (33) |
| Other tests naming it | `tests/test_install_units.sh`, `modules/monitoring/health-checks/tests/test_unit_path_audit.sh` (edit, not delete) |

Readers of `write-task-line-from-transcript.py` outside its own unit: `recall-notes.py` (check what it reads; edit first). Readers of the task-line files (`status/`): `require-task-line.py`, `record-claude-status.py`, `office-watchdog/check-office.py`, `remote-workers/worker-launch`, `tools/route-cards-to-workers`, `tools/secretary`, `hooks/lib/splitter.py`. So the writer can go only after those stop reading it or the hub task note replaces it (plan step 4.2). Until then: NOT yet (see B).

## B. Still has a reader: cannot go yet

| Thing | Remaining readers |
|---|---|
| `require-task-line.py` | `install-continuous-work.sh` hook line, `write-task-line-from-transcript.py`, `tools/board`, `tools/secretary`, `modules/hooks/lib/splitter.py`, 2 tests |
| `mark-board-working.sh` | `install-continuous-work.sh` (line 88, UserPromptSubmit hook), `keep-working-on-stop.py`, `test_work_hooks.sh`. Goes with the manager session (step 5), not before |
| `keep-working-on-stop.py` | `install-continuous-work.sh`, `remind-secretary-midturn.py`, `show-session-facts.sh`, `health-checks/run-health-checks.py`, `.github/protected-tier-p`, `tests/lib/board-parts/part2.sh`. Manager step 5 removes the hook first |
| `wake-idle-claude.sh` (idle flag `claude-idle`, `wake-request`) | `claude-wake.service`, `claude-route-now.service`, `start-claude-work.sh`, `show-session-facts.sh`, `remind-secretary-midturn.py`, `comms-app/serve-comms-app.py`, `comms-app/hub_wake.py`, `phase5/replies_live.py`, `health-checks/checks/check-status-now.sh`, `tools/check-queued-cards`, `tests/test_wake_replies_cutover.sh`. Largest set: the Wake button in the comms app still writes `wake-request` |
| Flag-file readers/writers (idle flag) | same set as `wake-idle-claude.sh` plus `tests/test_wake_idle_claude.sh`, `test_watchdog_age.sh` |

Order inside B: manager session stop (step 5) -> remove hook lines -> then delete `keep-working-on-stop.py`, `mark-board-working.sh`, `require-task-line.py`, `wake-idle-claude.sh` with their readers in one PR. The comms app Wake route (`hub_wake.py`) needs its own card first: it is a live user feature.

## C. Old timers (inventory says retire or fold)

From `tools/inventory-timers` on main (keep=17, unmarked=0). Unit files are in the repo; each is deleted with its `.service`, its name in the installer lists and the installer `rm -f` line (all in `install-continuous-work.sh` unless noted).

| Timer | Verdict | Where |
|---|---|---|
| `claude-wake`, `claude-route-now`, `claude-work` | retire | continuous-work/; wake and route-now `.service` call `wake-idle-claude.sh` (so B first); plan says Phase 5 step 17 may have deleted them: re-check |
| `task-line-writer` | retire | section A |
| `claude-flow`, `queue-ask`, `secretary`, `sweep-needs-you`, `label-issue-types`, `finish-deploy-requests`, `deadline-tick`, `dry-run-reminder`, `manager-reminders` | fold into clock | one clock tick runs each; keep `OnFailure=` |
| `run-health-checks` | fold into watchdog | `modules/monitoring/health-checks/` |
| `check-manager-session` | retire | `modules/monitoring/heartbeat/` (plus `install-heartbeat.sh`) |
| `brief-manager-pr` | retire | `modules/review-agent/` |
| `alarm-agent` | retire | `modules/claude/alarm-agent/` (also `wiki/plans/alarm-agent.md`) |
| `audit-manager-day`, `github-review`, `role-agent-planner`, `qa-notes`, `save-personal-configs`, `forward-browser-log`, `ux-walk`, `ux-walk-trigger`, `snap-live-app`, `render-private-wiki`, `social-secretary-today`, `archive-done-cards`, `log-memory-hogs`, `check-disk-usage`, `clean-claude-scratch`, `prune-podman-images`, `snapshot-disk-fill` | retire | per the inventory column 3 (replaced by hub, on-demand app or cleanups) |

Folded by #1861 to #1864, #1889, #1890: those cards moved the jobs; this step deletes only the old unit files. Before each delete run `git grep -l NAME` and move any reader first. The retire timers with an owner of `manager-session` wait for manager step 5.

## D. Board writers: does `tools/board` go?

Answer: NO, the file stays; only the writers go.

Evidence: `tools/board` is 2300+ lines and has many read or create commands used by live code. Count of calls by command (`git grep -hoE "tools/board [a-z-]+"`, modules and tools, not tests): `add` 15, `move` 6, `answered` 5, `next` 4, `list` 4, `archive-done` 4, `runs` 2, `ensure` 2, `cards-json` 2, plus `uses`, `updates`, `tag`, `snapshot`, `sets`, `open`, `on`, `lint`. About 110 files mention `tools/board`. `add`, `next`, `list`, `cards-json`, `runs`, `lint` are not column or label writes (they are not in `COLUMN_LABEL_WRITES`, `tools/board` line 2331), so sync does not replace them.

Delete in step 9 (the `COLUMN_LABEL_WRITES` set): `now`, `answered`, `sync-now`, `focus`, `agent`, `ensure-agent`, `adopt`, `move`, `qa-backfill`, `qa-close`, `verify`, `block`, `archive-done`, plus the `cutover.guard` block at line 2351 and the `import cutover` at line 145. Each still has callers (for example `board move` in `modules/sync/shim.py`, `board sync-now` in `tools/doing` line 101, `archive-done` in cleanups). Their callers must move to sync or `gh` first. `BREAK_GLASS` stays until the last callers are gone; the plan's proposal (no break-glass writer, use `gh` by hand) holds for the writers only. `tools/doing` stays (CLI kept, plan 4.2); its `sync-now` call and guard line go.

## E. Follower reverse import

`modules/ingest/follow.py` imports `HubError, call` from `modules/ingest/import_board.py` (line 21). That is the hub client, not a board-to-hub reverse write. The board-as-source part is the `follow` and `catchup` commands (board changes recorded as `board.update`). After switch `new` the board is a projection, so those commands go; readers: `follow.service.draft`, `follow.timer.draft` (drafts, no unit installed), `modules/sync/shim.py` (mentions it), `tests/ingest/test_import_board.py`, `tests/harness/scenarios/import-mid-create/`. `import_board.py` stays while Phase 5 import or the rollback path (plan: "a rollback means re-importing") is wanted. Decision for the manager: keep `import_board.py`, delete `follow` pass and the two `.draft` files.

## Verification

```
git ls-files PATH   # path exists
git grep -l NAME -- . ':!wiki'
tools/inventory-timers | tail -1
```

Result on main when written: every path in A to E listed by `git ls-files`; `inventory-timers` ended `keep=17 unmarked=0`.

## Open

- Does `recall-notes.py` read the task-line files? Check before deleting the writer.
- The comms app Wake button needs a replacement card.
- Re-run the greps right before the step-9 PR: the lists move.
