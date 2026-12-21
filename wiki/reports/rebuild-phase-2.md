# Phase 2 exit report: clock, deadman, repair run, E1 to E10 (#1954, part of #1728)
<!-- Index: Report: rebuild Phase 2 exit tests E1-E10 with pasted runs (#1954) || E9 and the live alert test waiting for the manager's install -->

Status: E1 to E8 and E10 pass. **E9 (the seeded fault on the live system) and the live alert test are waiting for the manager's install, and they are the open items: Phase 2 is not done until they have run.** Owner: the manager.

Plan: wiki/plans/rebuild-phase-2.md, sections "Exit tests" and "How each exit test runs". All runs were made on 2026-12-21 on a fresh checkout of main, on the fake clock, with fakes for claude, systemd and the channels. Nothing touched the live system. Output is pasted as printed; only the last lines are kept, and temp paths are replaced by TMP.

| Test | What | Result |
|---|---|---|
| E1 | one reminder per threshold, one pain signal | pass |
| E2 | 4 ticks an hour for 24 h | pass (fake clock) |
| E3 | mirror carries its write time | pass |
| E4 | stopped clock, deadman alert | pass |
| E5 | two fails start one repair, cap holds | pass |
| E6 | lock: no second run | pass |
| E7 | run past the limit is stopped | pass (scaled) |
| E8 | failed repair brings an alert | pass |
| E9 | seeded fault on the live system | waiting for the manager's install |
| E10 | deadlines in the hub | pass |
| live alert | real GitHub issue and ntfy message | waiting for the manager's install |

## E1: scenarios `clock-reminders`, `clock-reminders-jump`

```
$ tests/harness/run-scenario \
>   clock-reminders
ok: all steps and checks passed
$ tests/harness/run-scenario \
>   clock-reminders-jump
ok: all steps and checks passed
```

The idempotency-key mutation is in `tests/test_clock_tick.sh`.

## E2: scenarios `clock-24h`, `clock-24h-jump`

```
$ tests/harness/run-scenario \
>   clock-24h
ok: all steps and checks passed
$ tests/harness/run-scenario \
>   clock-24h-jump
ok: all steps and checks passed
```

Honest limit: 24 h is fake time. A real 24 h soak happens after the install and is reported, not a merge gate.

## E3: mirror

`python3 -I tests/clock/test_mirror.py` (a ResourceWarning line about an unclosed file in the test was dropped):

```
Ran 7 tests in 1.538s

OK
```

## E4: scenario `deadman-stopped-clock`

`tests/harness/run-scenario deadman-stopped-clock`, then `bash tests/test_deadman.sh` (with 4 mutations; long lines wrapped for phone width):

```
ok deadman-stopped-clock: alert at
  minute 36, once per channel, one
  recovered note
Ran 10 tests in 2.949s

OK
vps-stopped: rc=0 ok vps-stopped:
  vps-alive fails from 36 min after
  the last push
mutation one failure stops the rest:
  CAUGHT
mutation ok clears fail: CAUGHT
mutation record runs the original
  command: CAUGHT
mutation threshold 30 min: CAUGHT
ok: deadman tests
```

## E5 to E8: watchdog and repair run

`bash tests/test_watchdog.sh` runs the scenarios `watchdog-two-fails` (E5), `watchdog-lock` (E6), `repair-timeout` (E7) and `repair-fail` (E8), then 5 mutations (long lines wrapped for phone width):

```
watchdog-two-fails: rc=0
  ok: watchdog-two-fails
watchdog-lock: rc=0
  ok: watchdog-lock
repair-timeout: rc=0
  ok: repair-timeout
repair-fail: rc=0
  ok: repair-fail
mutation cap off: CAUGHT
mutation lock off: CAUGHT
mutation timeout codes off: CAUGHT
mutation fail ping off: CAUGHT
mutation marker escape off: CAUGHT
ok: watchdog tests
```

Honest limit (E7): the stop is proven at a scaled time plus a static check that the config says 1800 s. The real 30 min is not waited for.

## E10: deadlines in the hub

`bash tests/test_deadline_hub.sh` (last lines; includes the Phase 0 push test, run unchanged):

```
ok   hub import twice: still 2 rows
ok   import 1 sends 2
ok   import 2 sends 0
ok   no duplicates
ok   lost hub_id: no duplicates
ok   down: add exit 0
ok   down: warning shown
ok   down: done exit 0
ok   down: list works
ok   down: import fails loudly
ok   phase 0 push test
ALL OK
```

Honest limit: this ran against the local store and the stub, not a real hub.

## E9: seeded fault on the live system (waiting for the manager's install)

`tests/live/seed-fault-repair.sh` touches the live system and needs the install first (wiki/howto/install-clock-and-repair-run.md, "Needs the manager"). It has not been run. What exists now is the dry run on fakes, `bash tests/live/seed-fault-repair-dry-run.sh` (exit 0). Case 1 is the pass; cases 2 to 4 must fail, and do:

```
== case 1: one run, memory limit,
  handoff all fine
step: seed the fault
step: wait for one repair run and
  its handoff
trap: removing the seeded fault
repair-run starts: 1
unit memory limit: 2147483648
  (configured 2147483648)
handoff status=fixed exit_code=0
  checks=seed-fault
permission_denials: 0
SEED TEST PASSED
== case 2: wrong memory limit
  must fail
SEED TEST FAILED: 1 missed check(s)
== case 3: the watchdog never sees
  the fault must fail, marker removed
MISS: 0 repair runs started, wanted
  exactly 1 (lock or cap broken?)
SEED TEST FAILED: 2 missed check(s)
== case 4: two runs start must fail
SEED TEST FAILED: 1 missed check(s)
== case 5: kill while waiting, marker
  must be removed
ok: seed fault dry run
```

Open item: the manager runs `tests/live/seed-fault-repair.sh` after the install; the result goes on #1728.

## Live alert test (waiting for the manager's install)

`tests/live/deadman-real-alert.sh` stops the pings and expects a real GitHub issue and an ntfy message, then repeats with one channel blocked. It has not been run. The dry run on fakes, `bash tests/live/deadman-real-alert-dry-run.sh` (exit 0); cases 2 to 4 must fail, and do:

```
== case 1: both rounds pass
== round 1: stop the pings
  alert on github +2220s after the
    last ping
  alert on ntfy +2220s after the
    last ping
== round 2: stop the pings, channel
  github blocked
  alert on ntfy +2160s after the
    last ping
  channel github unblocked, waiting
    for the retry
DEADMAN ALERT TEST PASSED
== case 2: a channel never shows the
  alert must fail
MISS: round 2: no alert on ntfy
  within 40 min
== case 3: blocked channel does not
  catch up must fail
MISS: round 2: github did not catch
  up within 300s of the unblock
== case 4: a block that blocks
  nothing must fail
MISS: round 2: github did not catch
  up within 300s of the unblock
== case 5: kill while waiting, the
  pings must start again
ok: deadman real alert dry run
```

(Each failing case also prints a "FAILED: N missed check(s)" line; dropped here.) Open item: the manager runs `tests/live/deadman-real-alert.sh` after the install; the alert delays go on #1728.
