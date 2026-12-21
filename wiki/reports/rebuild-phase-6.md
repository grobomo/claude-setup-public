# Phase 6 exit report (draft): one writer, fewer timers, X1 to X5 (#1949, part of #1728)
<!-- Index: Report: rebuild Phase 6 exit tests X1-X5 with pasted dry runs (#1949) || draft: X4 red on one scenario, live run waiting for the manager -->

Status: **draft. X1 to X5 all pass on the harness (fixtures and fakes) except X4, and none passes live yet. X4 has one real red scenario on main (`rca-0009-handoff-lost`). Phase 6 is not done: the manager steps below, the delete (step 9) and the live run of `tests/live/phase6-exit.sh` are open.**

Plan: wiki/plans/rebuild-phase-6.md, step 10 and "How each exit test runs". Runs made on 2026-12-21 on a fresh checkout of main, host-direct, fake clock and fake gh. Nothing touched a real host or the real board. Output is pasted as printed; only the last lines are kept. I did not re-run the mutations here: each is in the PR that built the piece. The runs below are the unmutated ones.

| Test | What | Harness result | Live |
|---|---|---|---|
| X1 | one writer per board field | pass on harness | waiting for the live run: the real tree still has 60 rogue writers until step 9 |
| X2 | about 10 timers, at most 12 | pass on harness | waiting for the live run: the installers list 17 keep timers today |
| X3 | no long-running claude | pass on harness | `tools/check-no-long-claude` exits 0 here, but the manager session has not been retired |
| X4 | all scenarios green | **not green: 64 of 65 pass, 1 fails** | waiting for the live run |
| X5 | status page from the hub | pass on harness | browser check skipped here (low RAM); waiting for the live run |

## X1: one writer per field

`python3 -I tests/sync/test_audit.py` (clean tree passes, planted `gh issue edit --add-label` fails, runtime `rogue` compare):

```
.......
Ran 7 tests in 2.830s
OK
```

`python3 -I tests/sync/test_board_switch.py` (on `new`, a column or label write exits 0 and logs; `BREAK_GLASS=1` writes and logs). ResourceWarning lines about unclosed files in the test were dropped:

```
Ran 4 tests in 5.793s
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

Live half, for honesty: `tools/audit-board-writers` on the real tree today exits 1 with 60 rogue lines (36 column, 24 label; for example `tools/approval-queue`, `tools/board`, `modules/monitoring/repo-fingerprints/check-repo-fingerprints.py`). That is expected before step 9 (delete the old writers after 3 clean days), and it is why X1 is not live-green.

## X2: about 10 timers

`bash tests/test_timer_count.sh` (fixture sets; 13 keep fails, 10 passes):

```
ok   count is 10 keep
ok   strict passes when all marked
ok   plan lists only the retired one
ok   each fixture timer has an owner
ok   unmarked timer fails strict
ok   unmarked timer shown
ok   13 keep is over the limit
ok   real listing runs
```

Open item, the timer count: `tools/inventory-timers --count` on the real installers prints **17** (0 unmarked). The limit is 12. The plan's step 6b (fold the same-owner timers) and manager step 6 (run the commands `tools/inventory-timers --plan` prints) have to bring it down, then manager step 7 checks `systemctl list-timers`. Until then X2 fails live.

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

`tests/harness/run-all-scenarios` took 9 min 10 s; run it with a long timeout. The first run hit my 550 s cap while the last scenario was still queued; I ran the last two on their own (`--only 'w*'`: 2 pass). Totals across both: 65 scenarios, 64 pass, **1 fail**.

```
PASS pain-0032-past-due 2s
FAIL rca-0009-handoff-lost 2s
    FAIL: expect 1: GET /journal?task={t.id}: 0 items match {'type': 'handoff', 'body': {'next': 'resume'}}, wanted 1
PASS rca-0014-many-writers 1s
PASS vps-both-down 29s
PASS vps-restore 156s
PASS vps-stopped 49s
PASS watchdog-lock 5s
PASS watchdog-two-fails 7s
```

The failure repeats (3 of 3 single runs), so it is not load. The scenario came with #1792; I did not find the cause (the `{t.id}` in the failure text looks like an unfilled template in the expect line, a place to start). This card touches no code, so I did not fix it. **A separate card is needed**; X4 stays red until it is fixed or the scenario is retired with a record. `tests/live/phase6-exit.sh` takes X4 from the exit code of `run-all-scenarios`, so it will report FAIL live for the same reason.

## X5: status page

`python3 -I modules/comms-app/tests/test_status_page.py`:

```
PASS  hub down says so
PASS  hub down shows mirror and age
PASS  hub down no mirror
PASS  /hub-status 200 with lag and tick
PASS  /api/hub-status has lag
failed 0
```

`tools/check-comms-app-browser` here:

```
skipped: MemAvailable 377 MB < 800 MB (RAM admission, #636); say so in the PR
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

Manager steps (plan, "Needs the manager"), none done yet:

1. Board writer: `tools/cutover board shadow`, check the shadow report, then `tools/cutover board new`.
2. deploy-main installs the no-ops (step 7a) and the task-line files stop changing.
3. If still present: disable `claude-wake.timer`.
4. If still present: disable `claude-route-now.timer`.
5. After step 5b is confirmed on #1728: stop the manager session and its Stop-hook loop, then run `tools/check-no-long-claude`.
6. Fold the timers: run the commands `tools/inventory-timers --plan` prints (17 keep now, limit 12).
7. After 3 clean days: merge step 9 (delete the old writers), run `deploy-main`, check the timer count.

Other open items: fix or retire scenario `rca-0009-handoff-lost` (X4); then run `tests/live/phase6-exit.sh` on the real host and put its five lines on #1728; rerun the browser check on a host with enough RAM.
