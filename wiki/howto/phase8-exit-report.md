# Phase 8 exit report: failover drill dry run (#1728)
<!-- Index: Phase 8 exit report: failover drill dry run (#1728) || pasted dry run on the fakes, scenario and X-F6 waiting states (#2118) -->

Step 6 (card 8) of wiki/plans/rebuild-phase-8.md, run on a dev clone (not the live host) by worker claude2 on 2026-12-22. Model: wiki/howto/phase7-exit-report.md. No code was changed. The install how-to is wiki/howto/install-failover.md (#2072).

## Summary

- Drill script shellcheck: PASS
- Drill dry run on the fakes (4
  cases): PASS
- Unit tests tests/failover,
  fence store, receive epoch: PASS
- Harness failover scenarios (section 4): PASS, all written: part A #2125 (53ca261c), part B #2126 (86c06657). Full run on main fa28532b, 2026-12-22: 80 scenarios, 80 pass, 0 fail, 0 skip (#2131, section "All harness scenarios on main").
- Takeback bumps the epoch: built, #2071 (6d44e85c); its scenario runs in part B (#2126).
- X-F6 real drill: waiting for
  Phase 7 X6 and the manager

## Drill: shellcheck

```
$ shellcheck failover-drill.sh \
    failover-drill-dry-run.sh
(no output, exit 0)
```

## Drill: dry run on the fakes

Commands are shortened: the scripts are in tests/live/. The temp folder is shown as $W.

```
$ bash failover-drill-dry-run.sh
== case 1: all targets met
step: stop the main host's units
step: wait for the alert on every
  channel
step: promote the VPS
8
epoch: before 7, after 8
step: send one write with the old
  epoch
timeline (seconds after the last
good ping):
  last good ping      +0
  main units stopped  +60
  alert on $W/chA     +2160
  alert on $W/chB     +2160
  promote started     +2160
  promote finished    +3060
alert delay 2160s
promotion took 900s after the alert
DRILL PASSED
trap: starting the main host's
  units again
== case 2: slow promotion (4000 s)
  must fail
promotion took 4000s after the alert
MISS: promotion took 4000s after
  the alert (max 3600)
DRILL FAILED: 1 missed target(s)
trap: starting the main host's
  units again
== case 3: kill while waiting,
  units must restart
step: stop the main host's units
step: wait for the alert on every
  channel
failover-drill: interrupted
trap: starting the main host's
  units again
== case 4: promote exits 0 but the
  epoch did not move (must fail)
promotion took 900s after the alert
DRILL FAILED: 1 missed target(s)
trap: starting the main host's
  units again
ok: failover drill dry run
exit=0
```

Case 1 meets the targets: alert at 2160 s (36 min, inside the 37 min rule), promotion 900 s after the alert (under 3600 s), epoch 7 -> 8. Cases 2 and 4 fail as they must, and case 3 restarts the units from the trap.

## Unit tests

```
$ python3 -I -m unittest discover \
    -s tests/failover -p 'test_*.py'
Ran 36 tests in 23.306s
OK
$ python3 -I -m unittest discover \
    -s tests/hub \
    -p 'test_fence_store.py'
Ran 6 tests in 0.316s
OK
$ python3 -I -m unittest discover \
    -s tests/restore \
    -p 'test_receive_epoch.py'
OK
```

## Gaps found (not fixed here)

1. CLOSED (#2237): failover-* scenarios now exist (13 in tests/harness/scenarios/, written in #2125 and #2126; they cover the section 4 cases). Rerun on the stub, 2026-12-22, one `tests/harness/run-scenario NAME` each:
```
ok: failover-clock-jump
ok: failover-double-promote
ok failover-epoch-lost
ok: failover-full-cycle
ok failover-late-backup
ok failover-no-fence-confirm
ok failover-old-returns
ok failover-partition
ok: failover-promote-kill
ok: failover-rollback
ok failover-self-fence
ok: failover-stale-client
ok: failover-vps-dies
```
2. CLOSED (#2237): takeback bumps the epoch since #2071 (6d44e85c). `git grep -c epoch modules/restore/takeback` gives `modules/restore/takeback:18`.
3. CLOSED (#2243): a test file path after `-m unittest` fails under `-I` (it drops the test folder from the import path). The working form is `discover -s DIR -p 'test_*.py'`; the unit-test section above already uses it, and no wiki page shows the failing form (`git grep -n 'unittest tests/' -- wiki` finds nothing). Run on 2026-12-22:

```
$ python3 -I -m unittest discover \
    -s tests/hub \
    -p 'test_fence_store.py'
Ran 6 tests in 0.528s
OK
```

## Open items (manager)

- Route plan cards 6 and 7.
- The forced-command key lines, the fence-self drop-in and the provider power-off check (install-failover.md, steps 2 to 4).
- The real drill X-F6 (`tests/live/failover-drill.sh`): **waiting for Phase 7 X6 and the manager**; the phase is not done until it runs.

## All harness scenarios on main (#2131)

Worker clone at main fa28532b, host-direct (no `--container`, see tests/harness/README.md "Podman status"), 2026-12-22, wall time 4 min 19 s:

```
$ tests/harness/run-all-scenarios
...one PASS line per scenario...
80 scenarios: 80 pass, 0 fail,
  0 skip
```

The full 80 lines are in the PR of #2131.

