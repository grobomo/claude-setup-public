# Phase 6 exit report (draft): one writer, fewer timers, X1 to X5 (#1949, part of #1728)
<!-- Index: Report: rebuild Phase 6 exit tests X1-X5 with pasted dry runs (#1949) || draft: X1-X5 pass on the harness, live run waiting for the manager -->

Status: **draft, refreshed 2026-12-22 on main 7f13a67e (#2060). X1 to X5 all pass on the harness (fixtures and fakes), and none passes live yet except as noted below. Since the first draft: the timer fold (#1948, step 6b) and the later folds brought the installers from 17 to 12 keep timers (limit 12), so X2 now passes on the harness and the real-tree count is at the limit; the wake scripts got their homes (#1956); X4 is green (67 of 67). Phase 6 is not done: the manager steps below (6 and 7 for the live timer check), the delete (step 9) and the live run of `tests/live/phase6-exit.sh` are open.**

Plan: wiki/plans/rebuild-phase-6.md, step 10 and "How each exit test runs". Runs made on 2026-12-22 on a fresh checkout of main 7f13a67e, host-direct, fake clock and fake gh. Nothing touched a real host or the real board. Output is pasted as printed; only the last lines are kept, and lines over 38 columns are wrapped with a two-space indent (#1959). I did not re-run the mutations here: each is in the PR that built the piece. The runs below are the unmutated ones.

- X1, one writer per board field: pass on harness. Live: waiting for the live run; the real tree still has 61 rogue writers until step 9.
- X2, about 10 timers, at most 12: pass on harness. Live: waiting for the live run; the installers list 12 keep timers today (was 17 before #1948, 13 on 2026-12-21).
- X3, no long-running claude: pass on harness. Live: `tools/check-no-long-claude` exits 0 here, but the manager session has not been retired.
- X4, all scenarios green: pass on harness (67 of 67, after #1968). Live: waiting for the live run.
- X5, status page from the hub: pass on harness. Live: browser check skipped here (low RAM); waiting for the live run.

## X1: one writer per field

`python3 -I tests/sync/test_audit.py` (clean tree passes, planted `gh issue edit --add-label` fails, runtime `rogue` compare):

```
.......
Ran 7 tests in 5.757s
OK
```

`python3 -I tests/sync/test_board_switch.py` (on `new`, a column or label write exits 0 and logs; `BREAK_GLASS=1` writes and logs). ResourceWarning lines about unclosed files in the test were dropped:

```
Ran 4 tests in 14.296s
OK
```

`python3 -I tests/sync/test_shadow.py`:

```
Ran 6 tests in 0.003s
OK
```

`tests/harness/run-scenario board-one-writer`:

```
PASS board-one-writer
```

Live half, for honesty: `tools/audit-board-writers` on the real tree today exits 1 with 61 rogue lines (36 column, 25 label; for example `tools/approval-queue`, `tools/board`, `modules/monitoring/repo-fingerprints/check-repo-fingerprints.py`). That is expected before step 9 (delete the old writers after 3 clean days), and it is why X1 is not live-green.

## X2: about 10 timers

`bash tests/test_timer_count.sh` (fixture sets; 13 keep fails, 10 passes; real tree at most 12):

```
ok   count is 10 keep
ok   strict passes when all marked
ok   plan lists only the retired one
ok   each fixture timer has an owner
ok   unmarked timer fails strict
ok   unmarked timer shown
ok   13 keep is over the limit
ok   real tree keeps at most 12
  timers
ok   clean-own-tmp is folded and
  in the plan
ok   real tree: every timer is
  marked
ok   real tree: folded hosts still
  have OnFailure=
ok   real listing runs
```

Timer count, no longer open on the harness. `tools/inventory-timers --count` on main 7f13a67e (2026-12-22, #2060) prints `12`. (`tools/inventory-timers` prints `keep=12 unmarked=0`.) It was 17 before the fold (#1948, step 6b) and 13 in the 2026-12-21 draft. The limit is 12, so the installers are at it, and the test ratchet is now "real tree keeps at most 12 timers". The 12 kept: ci-health, claude-merge-sweep, deploy-main, weekly-report, clock, cleanups, send-heartbeat, security-checks, claude-guard-root-scan, login-alerts, login-root-jobs, watchdog. `clean-own-tmp` folded into cleanups since the draft. `tools/inventory-timers --plan` prints 39 disable commands for the retired and folded timers (manager step 6 below); after them, manager step 7 checks `systemctl list-timers`. X2 live still waits for those two manager steps: the real host lists timers, not the tree.

## X3: no long-running claude

`tests/harness/run-scenario no-long-claude` (a day of fake ticks; the last lines):

```
ok: tick 46: no claude between runs
ok: tick 47: run ended
ok: tick 47: run within the 30 min cap
ok: tick 47: no claude between runs
ok: no claude at the end of the day
```

`tools/check-no-long-claude` on this host: exit 0 (no `claude` older than 35 min). This host is a worker host, not the manager's, so it says nothing about the manager session (manager step 5).

## X4: all scenarios

First run (#1949): 65 scenarios, 64 pass, 1 fail: `rca-0009-handoff-lost`, "0 handoff entries" in the journal.

Cause (#1968): a false red. `run-all-scenarios` ran every scenario on the default target, the hub stub. The stub keeps state in memory, so the scenario's kill loses the handoff; `tests/test_harness_rca_1792.sh` wants that fail on purpose (it proves kill restarts). On the real hub (`--target hub`) the scenario passes. It also failed at 527c840c^, so it was not a regression.

Fix (#1968): a scenario can name its default target in `setup.json` (`"target": "hub"`); `run-scenario` uses it only when neither `--target` nor `HUB_TARGET` is given. rca-0009 sets it. Fresh `tests/harness/run-all-scenarios` (2026-12-22, host-direct, last lines; rerun on main 7f13a67e for #2060, exit 0 in two halves, 50 and 17 scenarios):

```
PASS vps-restore 37s
PASS vps-stopped 10s
PASS watchdog-lock 1s
PASS watchdog-two-fails 2s
67 scenarios: 67 pass, 0 fail,
  0 skip
```

`tests/live/phase6-exit.sh` takes X4 from the exit code of `run-all-scenarios`, so the live run now sees the same green.

## X5: status page

`python3 -I modules/comms-app/tests/test_status_page.py`:

```
PASS  hub down says so
PASS  hub down shows mirror and age
PASS  hub down no mirror
PASS  /hub-status 200 with lag
  and tick
PASS  /api/hub-status has lag
failed 0
```

`tools/check-comms-app-browser` here:

```
skipped: MemAvailable 371 MB
  < 800 MB (RAM admission,
  #636); say so in the PR
```

So the browser half of X5 did not run in this report. The exit script's X5 line treats that as SKIP, not PASS.

## The exit script and its dry run

`bash tests/live/phase6-exit-dry-run.sh` (tests `tests/live/phase6-exit.sh` on fixture commands: all pass; each of X1 to X5 failing alone exits 1, names the check and prints "add manager label"; an X5 skip is not red; systemctl failing; timer count over the limit):

```
phase6-exit-dry-run: ok
```

## What a dry run cannot prove

- It uses fake gh, a fake clock and fixture timer sets. It does not read the real board, so it cannot show that GitHub has no second writer, only that the tree has none after step 9.
- It does not count real systemd timers (X2 live reads the user and system timer lists) or find a real manager session (X3 live).
- The status page test uses the hub stub, not the real hub, and the browser check did not run.
- The sync rate limit and 3 clean days with 0 rogue writes are only seen in shadow on the real board.
- The exit script's PASS lines come from the same tools the tests use, so a bug in a tool would show in both; the mutation in each building PR is the guard against that.

## Open items

Manager steps (plan, "Needs the manager"), none done yet. Refreshed for #2060 on main 7f13a67e.

## Needs the manager

1. Board writer: `tools/cutover board shadow`, check the shadow report, then `tools/cutover board new`.
2. deploy-main installs the no-ops (step 7a) and the task-line files stop changing.
3. If still present: disable `claude-wake.timer` (also in the step 6 list).
4. If still present: disable `claude-route-now.timer` (also in the step 6 list).
5. After step 5b is confirmed on #1728: stop the manager session and its Stop-hook loop, then run `tools/check-no-long-claude`.
6. Fold the timers: run the 39 commands `tools/inventory-timers --plan` prints. Each is `systemctl --user disable --now NAME`; below, `$D` stands for that prefix (phone width). This leaves 12 keep timers, at the limit of 12.

```
D="systemctl --user disable --now"
$D save-personal-configs.timer
$D forward-browser-log.timer
$D alarm-agent.timer
$D audit-manager-day.timer
$D archive-done-cards.timer
$D claude-flow.timer
$D claude-route-now.timer
$D claude-wake.timer
$D claude-work.timer
$D gh-limit-alert.timer
$D github-review.timer
$D log-memory-hogs.timer
$D qa-notes.timer
$D queue-ask.timer
$D secretary.timer
$D sweep-needs-you.timer
$D task-line-writer.timer
$D ux-walk-trigger.timer
$D ux-walk.timer
$D label-issue-types.timer
$D finish-deploy-requests.timer
$D role-agent-planner.timer
$D claude-usage-report.timer
$D deadline-tick.timer
$D render-private-wiki.timer
$D snap-live-app.timer
$D check-disk-usage.timer
$D clean-claude-scratch.timer
$D prune-podman-images.timer
$D snapshot-disk-fill.timer
$D run-health-checks.timer
$D check-manager-session.timer
$D run-security-guard.timer
$D renew-server-cert.timer
$D brief-manager-pr.timer
$D social-secretary-today.timer
$D dry-run-reminder.timer
$D clean-own-tmp.timer
$D manager-reminders.timer
```

7. After 3 clean days: merge step 9 (delete the old writers), run `deploy-main`, check the timer count (`systemctl list-timers`; 12 expected).

Other open items: run `tests/live/phase6-exit.sh` on the real host and put its five lines on #1728; rerun the browser check on a host with enough RAM.
