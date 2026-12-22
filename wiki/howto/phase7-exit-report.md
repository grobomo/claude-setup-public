# Phase 7 exit report: X1 to X6 (#1728)
<!-- Index: Phase 7 exit report: X1 to X6 (#1728) || pasted runs of the VPS restore exit tests, gaps and open items (#1996) -->

Step 7 of wiki/plans/rebuild-phase-7.md, run on a dev clone (not the live host) by worker claude4 on 2026-12-21. Plan: X1 to X6 are defined in that plan. Model: wiki/howto/phase6-exit-report.md. No code was changed.

## Summary

- X1: alert within 37 min: PASS
  (scenario)
- X2: restore within 60 min: PASS
  (scenario)
- X3: receiver safety: FAIL on this
  host (disk 83%)
- X4: third watcher: PASS (scenario)
- X5: takeback: PASS (scenario)
- X6: real drill: waiting for the
  manager

## X1, X2: scenario vps-restore

Commands are shortened: run-scenario is tests/harness/run-scenario; the dry run is tests/live/restore-drill-dry-run.sh.

```
$ run-scenario vps-restore
ok vps-restore: alert at 36 min, hub
up 1021 s after it (restore 0.4 s +
manual 1020 s), lost 3 of 3 events,
integrity ok
```

Alert at 36 min is inside the "at most 37 min" rule. Restore plus manual steps is 1021 s, under 3600 s. "lost 3 of 3" meets the target because the assertion `lost <= EV` allows losing up to EV events, and here EV is 3 (one tick of events). The rule bounds the loss to one tick; it does not mean all events pass.

## X4: scenario vps-both-down

```
$ run-scenario vps-both-down
ok vps-both-down: no alert while one
host pings; one alert on ['second-a',
'second-b'] at minute 71 (grace 70);
one recovered
```

## X5: scenario main-takeback

```
$ run-scenario main-takeback
ok main-takeback: refuse, ship (6 ->
10 events, old db kept), diverged
reported (+2), skip, kill+rerun same
end
```

## X3 and the unit tests

The card says `python3 -I -m pytest tests/restore tests/deadman`. pytest is not installed on this host, and the tests are unittest based, so I ran them with unittest.

```
$ python3 -I -m unittest discover \
    -s tests/deadman -p 'test_*.py'
Ran 27 tests in 24.4s
OK
```

tests/deadman (backup stale, third watcher ping, channels, backends): PASS.

```
$ python3 -I -m unittest discover \
    -s tests/restore -p 'test_*.py'
Ran 60 tests in 22.5s
FAILED (failures=33, errors=1)
```

tests/restore: FAIL here. The cause I found: this clone's disk is 83% full, and `receive-backup` and `restore-hub` refuse above 80% (`refused: disk 82% >= 80%`). The tests do not fix the disk figure, so they depend on the host. Moving TMPDIR to /dev/shm (tmpfs) cut it to failures=8, errors=6, with different asserts (stored copy and backup-ok not as expected); I did not find that cause. So X3 has no clean pass in this run. The scenarios above passed because they set a fake disk figure.

## X6: drill dry run on the fakes

```
$ bash restore-drill-dry-run.sh
(default: case 1 FAILED, restore-hub
refused: disk 82% >= 80%)
$ RESTORE_DISK_MAX_PCT=95 bash \
    restore-drill-dry-run.sh
ok: restore drill dry run
```

With the disk limit raised, the dry run passes: case 1 meets all targets, case 2 (slow restore, 4000 s) fails as it must, case 3 (kill while waiting) restarts the units. The real X6 is **waiting for the manager**.

## Gaps found (not fixed here)

1. Disk guard makes tests/restore and the drill dry run host dependent: both fail on a host above 80% disk. Fix: tests set `RESTORE_FAKE_DISK_PCT` and `RECEIVE_FAKE_DISK_PCT` (the dry run too). Note the unit tests overwrite `RECEIVE_DISK_MAX_PCT` themselves, so raising it from outside does not help.
2. The card and plan name pytest, which is not installed; run the tests with unittest or install pytest.
3. The dry run prints "over the 35 min limit" for an alert at 36 min, while the pass rule is 37 min (wording only).
4. After the disk fix, tests/restore needs a re-run on a host with room, to show X3 passing.

## Open items (manager)

- Second channel secret for the third watcher (wiki/howto/install-vps-restore.md).
- The VPS key and forced-command lines.
- The real drill X6 (`tests/live/restore-drill.sh`); the phase is not done until it runs.
