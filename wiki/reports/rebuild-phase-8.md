# Phase 8 exit report: failover scenarios (#2201, part of #1728)
<!-- Index: Report: rebuild Phase 8 failover scenarios with pasted runs (#2201) || X-F6 real drill waiting for the manager -->

Status: every scenario, test and mutation below passes. **X-F6 (the real drill) is waiting for the manager, and it is the open item: Phase 8 is not done until it has run.**

Plan: wiki/plans/rebuild-phase-8.md, step 8 ("an exit report lists each scenario run"). All runs were made on 2026-12-22 on a fresh checkout of main, host-direct, on the fake clock, under `nice -n 10`, one after another. Nothing touched a real host. Output is pasted as printed, with long lines wrapped to 36 columns and temp directory names replaced by TMP. Two scenarios not named on the card (stale-client, vps-dies) are in the same test files, so they are run and listed too.

| Item | What | Result |
|---|---|---|
| failover-clock-jump | clock +1d then -1d | pass, mutation caught |
| failover-double-promote | two promotes, one winner | pass, mutation caught |
| failover-epoch-lost | epoch file emptied | pass, mutation caught |
| failover-full-cycle | alert, promote, takeback | pass, mutation caught |
| failover-late-backup | late old-epoch backup | pass, mutation caught |
| failover-no-fence-confirm | old host not confirmed off | pass, mutation caught |
| failover-old-returns | old hub comes back | pass, mutation caught |
| failover-partition | partition then heal | pass, mutation caught |
| failover-promote-kill | kill at each promote step | pass, mutation caught |
| failover-rollback | abort before VPS writes | pass, mutation caught |
| failover-self-fence | self-fence path | pass, mutation caught |
| failover-stale-client | old host alive after promote | pass, mutation caught |
| failover-vps-dies | VPS hub killed, restarted | pass, mutation caught |
| tests/failover/ (3 files) | epoch authority, fence-self, promote | pass |
| test_fence_store.py | hub fence store | pass |
| test_receive_epoch.py | receiver epoch check | pass |
| test_takeback.py | takeback | pass |
| failover-drill-dry-run.sh | drill logic on fakes | pass |
| shellcheck failover-drill.sh | lint | pass |
| X-F6 | real drill | waiting for the manager |

## Scenarios 1: part A (7 scenarios, each with its mutation)

`bash tests/test_failover_scenarios_2125.sh` (runs each scenario, then each with one change to the real code via tools/run-mutation, which uses a temp copy). Exit 0, 1 min:

```
ok failover-stale-client: old host
alive after promotion: write
refused, new hub took 5 events at
epoch 1
ok failover-old-returns: old hub
back with its old DB (3 events,
kept): writes refused, new hub is
the one winner
ok failover-partition: partition:
old hub kept writing 4 events at
epoch 0 (listed, never merged); its
backup was refused; heal fenced it
ok failover-self-fence: self-fence
path: hub stopped, role fenced in
its db, a restart refuses writes
ok failover-no-fence-confirm: old
host not confirmed off: promote
exit 3, epoch still 0, only the
check step ran
ok failover-epoch-lost: epoch file
emptied: get and bump exit 3,
promote exit 4, file never reset,
never below 5
ok failover-late-backup: late
epoch-0 backup refused, the epoch-1
copy stays
caught failover-stale-client:
FAIL: old hub write not 409
stale_epoc
caught failover-stale-client:
FAIL: old hub write not 409
stale_epoc
caught failover-old-returns:
FAIL: old hub write not 409
stale_epoc
caught failover-partition:   FAIL:
old hub write after the heal not
caught failover-self-fence:   FAIL:
old hub write not 409 stale_epoc
caught failover-no-fence-confirm:
FAIL: promote without confirmation
exi
caught failover-epoch-lost:   FAIL:
authority ('get',) on an empty f
caught failover-late-backup:
FAIL: late old-epoch backup
accepted:
```

"caught" means the mutated code made the scenario FAIL, as it must. The stale-client line shows twice because that scenario has two mutations (the store check and the hub's 409 code, #2152).

## Scenarios 2: part B (6 scenarios, each with its mutation)

`bash tests/test_failover_scenarios_b_2126.sh`. Exit 0:

```
failover-double-promote: ok:
failover-double-promote: one winner
(exit 0), one refused (exit 4),
authority 1, old epoch 409
failover-promote-kill: ok:
failover-promote-kill: killed at
each of 8 steps and re-run: same
end state (1, (1, 'primary'))
failover-vps-dies: ok:
failover-vps-dies: hub killed after
3 writes, restarted on its db:
epoch 1 primary, 8 events kept, no
re-bump
failover-rollback: ok:
failover-rollback: before VPS
writes: VPS fenced, epoch stays 1,
main adopts it; after: takeback
ships 5 events (plus fence events),
epoch 2, old db kept
failover-clock-jump: ok:
failover-clock-jump: clock +1d then
-1d: lease ttl on the hub clock,
event times from it, epoch fence
unmoved
failover-full-cycle: ok:
failover-full-cycle: alert at +40
min (refused at +10), promote to
epoch 1, takeback to epoch 2, old
db kept
mutation failover-double-promote:
CAUGHT
mutation failover-promote-kill:
CAUGHT
mutation failover-vps-dies: CAUGHT
mutation failover-rollback: CAUGHT
mutation failover-clock-jump:
CAUGHT
mutation failover-full-cycle:
CAUGHT
ok: failover scenarios part B tests
```

## Unit tests

`python3 -I FILE` for each, last lines of output (all exit 0):

```
==
tests/failover/test_epoch_authority.
py
------------------------------------
----------------------------------
Ran 9 tests in 3.394s

OK
rc=0
==
tests/failover/test_fence_self_units
.py
------------------------------------
----------------------------------
Ran 2 tests in 0.007s

OK
rc=0
== tests/failover/test_promote.py
Ran 29 tests in 33.047s

OK
fenced
rc=0
== tests/hub/test_fence_store.py
------------------------------------
----------------------------------
Ran 6 tests in 0.322s

OK
rc=0
==
tests/restore/test_receive_epoch.py
------------------------------------
----------------------------------
Ran 5 tests in 1.163s

OK
rc=0
== tests/restore/test_takeback.py
------------------------------------
----------------------------------
Ran 17 tests in 9.486s

OK
rc=0
```

## Drill dry run and shellcheck

`bash tests/live/failover-drill-dry-run.sh` (exit 0). It ends with its own "ok" line; case 2 (slow promotion), case 3 (kill, units restart) and case 4 (epoch did not move) are the failure paths and they fail as they must:

```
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
  last good ping      +0     epoch
100000
  main units stopped  +60
  alert on TMP/chA  +2160
  alert on TMP/chB  +2160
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
```

`shellcheck tests/live/failover-drill.sh`: no output, exit 0.

## X-F6: the real drill (waiting for the manager)

`tests/live/failover-drill.sh` is the only test that touches real hosts and measures real minutes. It has not been run: it needs the manager and a window the manager names (plan, step 6 of the rollout). Until it runs, wall-clock failover time is unproven; the scenarios prove order and budget on the fake clock only.

## Open items

- X-F6: the manager runs `tests/live/failover-drill.sh`; the numbers (alert delay, promotion minutes, epoch before and after) go on #1728.
- Failures: none. No run failed, so nothing is listed with output.
