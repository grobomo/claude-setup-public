# Report: what is left of Phases 6 and 7 and of the timer count (#2630, part of #1728)
<!-- Index: Report: P0 audit of Phase 6 and 7 exit tests and non-keep timers (#2630) || read-only snapshot of main on 2026-12-24 -->
Topics: board-and-github workers testing

Snapshot of main (8a5e8ce6d) on 2026-12-24. Sources: plans `wiki/plans/rebuild-phase-6.md` and `rebuild-phase-7.md`, their exit reports `wiki/reports/rebuild-phase-6.md` and `rebuild-phase-7.md`, `wiki/inventory/timers.tsv`, `tools/inventory-timers`. "Live" means a run on the real hosts; this snapshot ran on a worker host, so it re-ran nothing live and quotes the reports' dated runs.

## Exit tests

| Test | Harness | Live run | Waits on |
|---|---|---|---|
| P6 X1 one writer | pass (report 2026-12-22) | no: 61 rogue writers on the real tree | step 9, after 3 clean days with board switch `new`; the manager's `tools/cutover board shadow`, then `new` |
| P6 X2 about 10 timers | pass (12 keep, limit 12) | no | manager runs the `inventory-timers --plan` disables (below); step 9 |
| P6 X3 no long claude | pass | no: manager session not retired | manager step 5 (stop the session and Stop-hook loop), after Phase 5 step 5b |
| P6 X4 all scenarios | pass (67 of 67) | no | the manager's live run of `tests/live/phase6-exit.sh` |
| P6 X5 status page | pass | no: browser check skipped (RAM) | manager live run on a host with RAM |
| P7 X1 VPS alerts in 35 min | pass (36 min) | no | X6 |
| P7 X2 restore in 60 min | pass on fake clock (1021 s) | no | X6 |
| P7 X3 receiver safety | pass | n/a (local) | nothing |
| P7 X4 third watcher | pass | no | X6 |
| P7 X5 takeback | pass | no | X6 |
| P7 X6 real drill | dry run only | no | the manager runs `tests/live/restore-drill.sh` (wiki/howto/install-vps-restore.md) |

Evidence: P6 rows from the "Status" list of `wiki/reports/rebuild-phase-6.md`; P7 rows from the table in `wiki/reports/rebuild-phase-7.md`. P6 also needs Phase 5's clean days first (plan 6 status line). Nothing on this table waits on a card a worker can build: every live step is the manager's or time.

## Timers

`tools/inventory-timers` reads the unit files in the tree (`modules/`), which is what deploy-main installs. Today it prints `keep=12 unmarked=0`, and `--count` prints 12 (limit 12). It lists 29 timers: 14 keep (12 on main, 2 on the VPS, decision 0177), 15 not keep (4 fold, 11 retire). The live host list was not readable from a worker host (`systemctl --user list-timers` here shows only 2 system timers), so the live count is the manager's check: `--plan` prints 15 disables for the tree.

| Timer | Mark | Open card or PR | State |
|---|---|---|---|
| claude-flow | fold clock | #2278 (#2581) open | job built, PR open |
| ux-walk-trigger | retire | #2299 (#2606) open | PR open |
| secretary | fold clock | none | job in `user-jobs-fast.d`; in `retired-units.d`; unit file still in tree |
| archive-done-cards | retire cleanups | none | in `retired-units.d`; unit file in tree |
| gh-limit-alert | fold cleanups | none | in `retired-units.d`; unit file in tree |
| log-memory-hogs | retire cleanups | none | in `retired-units.d`; unit file in tree |
| snapshot-disk-fill | retire cleanups | none | in `retired-units.d`; unit file in tree |
| run-health-checks | fold watchdog | none | not in `retired-units.d`, no clock job: not built |
| claude-wake | retire | none | waits on the manager session retire (P6 manager steps 3 and 5) |
| claude-work | retire | none | same |
| phase5-builds-tick, phase5-export-events, phase5-planner-tick, phase5-review-tick, phase5-shadow-tick | retire hub-dispatcher-replaces | none | wait on the hub dispatcher taking over (Phase 5 live) |

Folds already in Verify (#2595-#2621) are not in this list: they are gone from the tree. The `--plan` count of 15 equals the rows above (5 phase5 + 10 others).

## Cards a worker can build now

1. Fold run-health-checks into the clock. Files: `modules/monitoring/health-checks/`, new `modules/clock/user-jobs.d/run-health-checks` and `.json`, `modules/claude/continuous-work/retired-units.d/run-health-checks` (check where its unit is installed first). Done when: `tools/inventory-timers --plan` no longer lists it, `tests/test_timer_count.sh` passes, the job keeps `OnFailure=` pain, one lock.
2. Delete the 5 retired-and-registered unit files (archive-done-cards, gh-limit-alert, log-memory-hogs, snapshot-disk-fill, secretary) from the tree. Files: those `.timer` and `.service` files, installer lines, their tests. Done when: `inventory-timers` lists 5 fewer non-keep rows, X2 holds, tests pass. Caveat: plan step 9 says delete only after 3 clean days, so a worker should ask the manager first (this card may be blocked).
3. Nothing else: claude-flow and ux-walk-trigger have open PRs; claude-wake, claude-work and phase5-* wait on the manager. Phase 6 and 7 exit tests need no new worker card; the live runs are the manager's.
