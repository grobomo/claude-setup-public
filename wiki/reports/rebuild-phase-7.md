# Phase 7 exit report: restore on the VPS, X1 to X6 (#1928, part of #1728)
<!-- Index: Report: rebuild Phase 7 exit tests X1-X6 with pasted runs (#1928) || X6 real drill waiting for the manager -->

Status: X1 to X5 pass. **X6 (the real drill) is waiting for the manager, and it is the open item: Phase 7 is not done until it has run.**

Plan: wiki/plans/rebuild-phase-7.md, sections "Exit tests" and "How each exit test runs". All runs below were made on 2026-12-21 on a fresh checkout of main, host-direct (podman is not installed here), on the fake clock. Nothing touched a real host. Output is pasted as printed; only the last lines are kept.

| Test | What | Result |
|---|---|---|
| X1 | main stopped, the VPS alerts at most 37 min after the last ping | pass |
| X2 | restore within 60 min of the alert | pass on the fake clock; real time is X6 |
| X3 | receiver safety | pass |
| X4 | third watcher, both hosts down | pass |
| X5 | takeback | pass |
| X6 | real drill | waiting for the manager |

## X1 and X2: scenario `vps-restore`

`tests/harness/run-scenario vps-restore` (long lines wrapped for phone width):

```
ok vps-restore: alert at 36 min, hub
  up 1021 s after it (restore 0.5 s +
  manual 1020 s), lost 3 of 3 events,
  integrity ok
```

Reading it: the alert came at minute 36 (the first check after 35 min of silence; the plan's pass rule is "at most 37 min", so this is inside it). The hub was answering 1021 s after the alert, far under the 3600 s budget. "lost 3 of 3" is the loss against the allowed maximum of one tick (3 events): the test fails above 3, so 3 is a pass at the limit. `integrity_check` is ok.

X1 mutation: `STALE = 35 * 60` in `modules/deadman/deadman-check` changed to `45 * 60` (tools/run-mutation, temp copy; long lines wrapped for phone width):

```
CAUGHT
  FAIL: first alert 46 min after the
    las
```

Honest limits: the 1021 s is the fake-clock sum of recorded manual-step costs plus a real, local `restore-hub` run on a small fixture. It proves order and budget, not real minutes. The two extra X1 cases in the plan (backup stale variant, a second hour adds no alert) and the X2 mutations (wrong file, truncated copy) are covered only as far as `tests/restore/*` (X3 below) and the deadman tests go; I did not re-run each as a separate scenario here.

## X3: receiver safety

`python3 -I tests/restore/test_receive_backup.py` (bad hash, corrupt DB, symlink target, huge claimed size, shell command in `SSH_ORIGINAL_COMMAND`), plus the other restore tests and the forced-command test (long lines wrapped for phone width):

```
test_receive_backup.py  Ran 18 tests
  in 36.512s  OK
test_restore_hub.py     Ran 19 tests
  in 18.368s  OK
test_ship_backup.py     Ran 13 tests
  in 12.871s  OK
test_takeback.py        Ran 10 tests
  in 10.494s  OK
test_ssh_forced_command.sh:
ok: round trip over ssh
ok: client command ignored
PASS
```

## X4: scenario `vps-both-down`

`bash tests/test_vps_both_down.sh` (the scenario plus 4 mutations; long lines wrapped for phone width):

```
vps-both-down: rc=0 ok vps-both-down:
  no alert while one host pings; one
  alert on ['second-a', 'second-b'] at
  minute 71 (grace 70); one recovered
mutation fake check never alerts:
  CAUGHT
mutation ping is skipped: CAUGHT
mutation fake check ignores the grace:
  CAUGHT
mutation alert on one channel only:
  CAUGHT
ok: vps-both-down tests
```

Note: this test takes several minutes; a first run under a 280 s timeout was cut off after two mutations, the second run under 590 s finished (exit 0).

## X5: scenario `main-takeback`

`tests/harness/run-scenario main-takeback` (also run through `bash tests/test_main_takeback_scenario.sh`, same line; long lines wrapped for phone width):

```
ok main-takeback: refuse, ship (6 ->
  10 events, old db kept), diverged
  reported (+2), skip, kill+rerun same
  end
```

Mutation: the hub stop removed from the `freeze` step of `modules/restore/takeback` (long lines wrapped for phone width):

```
CAUGHT
  FAIL: freeze: vps hub up True, vps
    clo
```

## X6: the real drill (waiting for the manager)

`tests/live/restore-drill.sh` is the only test that touches real hosts and measures real minutes. It has not been run; it needs the manager (see wiki/howto/install-vps-restore.md, "Needs the manager"). Until it runs, wall-clock restore time is unproven (plan risk list).

What exists now is the dry run on fakes, `bash tests/live/restore-drill-dry-run.sh`, which shows the script's logic and its failure path:

```
restored event=4 age=72
timeline (seconds after the last good
  ping):
  last good ping      +0     epoch
    100000
  main units stopped  +60
  alert on chA  +2160
  alert on chB  +2160
  restore-hub started +2160
  restored hub answers +2760
alert delay 2160s (over the 35 min
  limit)
restore took 600s after the alert
event ids: main 4, restored 4
DRILL PASSED
== case 2: slow restore (4000 s) must
  fail
MISS: restore took 4000s after the
  alert (max 3600)
DRILL FAILED: 1 missed target(s)
== case 3: kill while waiting, units
  must restart
restore-drill: interrupted
trap: starting the main host's units
  again
ok: restore drill dry run
```

(The "over the 35 min limit" line is the drill's own note: 2160 s is 36 min, inside the 37 min pass rule above; the dry run's case 1 passes.) Temp directory names were removed from the paste. Long lines wrapped for phone width.

Open item: manager runs `tests/live/restore-drill.sh`; the numbers (alert delay, restore minutes, event ids) go on #1728.
