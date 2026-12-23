# Phase 2 exit report: E1 to E10 (#1728)
<!-- Index: Phase 2 exit report: E1 to E10 (#1728) || pasted runs of the clock, deadman and repair exit tests; E9 and the live alert wait for the manager (#2115) -->

Step 7 of wiki/plans/rebuild-phase-2.md, run on a dev clone (a git worktree of main at 11c4605d, not the live host) by worker claude6 on 2026-12-22. E1 to E10 are defined in that plan. Model: wiki/howto/phase7-exit-report.md. No code was changed.

Commands are shortened: run-scenario is tests/harness/run-scenario. Output is trimmed to the last lines.

## Summary

- E1 reminders once each: PASS
- E2 4 ticks an hour, 24 h: PASS
  (fake clock plus real timer
  spelling; no real 24 h soak)
- E3 mirror write time: PASS
- E4 stopped clock alert: PASS
  (scenario; live part waits)
- E5 two fails start one run: PASS
- E6 lock: PASS
- E7 30 min stop: PASS (scaled)
- E8 failed repair alert: PASS
- E9 seeded fault on live: waiting
  for the manager's install
- E10 deadlines in the hub: PASS
- Live alert test: waiting for the
  manager's install

## E1: scenarios clock-reminders, clock-reminders-jump

```
$ run-scenario clock-reminders
ok: all steps and checks passed
$ run-scenario clock-reminders-jump
ok: all steps and checks passed
```

The first scenario walks a 60 min deadline in 15 min ticks (one reminder per threshold, one pain signal, no extra from repeated ticks). The second jumps from 10% to 130% (all three reminders and the pain signal once each).

## E2, E3: clock-24h, mirror tests, real timer

```
$ run-scenario clock-24h
ok: all steps and checks passed
$ run-scenario clock-24h-jump
ok: all steps and checks passed
$ bash tests/clock/test_onfailure.sh
ok: systemd-analyze verify
ok: timer spelling (slots: 00 15 30
45 )
ok: OnFailure unit fired 2 times from
the throwaway timer (Result=exit-code
...)
ok: clock unit tests
$ python3 -I -m unittest discover \
    -s tests/clock -p 'test_*.py'
Ran 30 tests in 5.0s
OK
```

E2 is proven on the fake clock (96 ticks, 4 an hour; a 3 h jump runs one catch-up tick) plus the real timer spelling. A real 24 h soak is not run here (plan: after the install, reported, not a merge gate). E3 is tests/clock/test_mirror.py, part of the 30 tests.

## E4: scenario deadman-stopped-clock

```
$ run-scenario deadman-stopped-clock
ok deadman-stopped-clock: alert at
minute 36, once per channel, one
recovered note
```

Alert at minute 36 is inside the 35 min rule plus one check interval. The live half (real GitHub and second channel) is `tests/live/deadman-real-alert.sh`, see "Waiting for the manager".

```
$ python3 -I -m unittest discover \
    -s tests/deadman -p 'test_*.py'
Ran 51 tests in 39.8s
OK (skipped=6)
```

The 6 skips are the webpush crypto tests (python3-cryptography is not installed on this host). They run in a podman container with the distro package instead (#2232):

```
$ bash tests/test_deadman_webpush_
    container.sh
Ran 6 tests in 0.744s
OK
Ran 6 tests in 2.273s
OK
ok webpush tests: 0 skips in podman
```

## E5, E6: watchdog scenarios

```
$ run-scenario watchdog-two-fails
ok: watchdog-two-fails
$ run-scenario watchdog-lock
ok: watchdog-lock
$ python3 -I -m unittest discover \
    -s tests/watchdog -p 'test_*.py'
Ran 20 tests in 5.2s
OK
```

## E7, E8: repair scenarios

```
$ run-scenario repair-timeout
ok: repair-timeout
$ run-scenario repair-fail
ok: repair-fail
```

E7 runs at a scaled limit; the shipped value 1800 is checked statically. The real 30 min is not waited for (plan risk).

## E10: deadlines in the hub

```
$ bash tests/test_deadline_hub.sh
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

## Live scripts: shellcheck and dry run on the fakes

```
$ shellcheck -S warning \
    tests/live/seed-fault-repair.sh \
    tests/live/deadman-real-alert.sh
(no output, exit 0)
$ bash tests/live/\
    seed-fault-repair-dry-run.sh
...
ok: seed fault dry run
$ bash tests/live/\
    deadman-real-alert-dry-run.sh
...
ok: deadman real alert dry run
```

Each dry run runs five cases. Case 1 must pass; cases 2 to 4 are deliberately broken fakes and must be caught. The `MISS:` lines in their output (for example "0 repair runs started, wanted exactly 1") are those expected catches, not failures. The last case kills the script while it waits and checks the cleanup.

## Waiting for the manager's install

Owner: the manager. Both need the install steps in wiki/howto/install-clock-and-repair-run.md (section "Needs the manager": units, system user, VPS key, VPS token, second-channel secret), because a root unit needs a gsu run.

- E9: `tests/live/seed-fault-repair.sh` (how-to step 7). Expect one real repair run from the root unit, tool calls inside the allow-list, the configured memory limit, and a handoff in the spool. Also run `tests/live/check-repair-login.sh` first (step 6).
- Live alert test: `tests/live/deadman-real-alert.sh` (how-to step 8). Expect a real GitHub issue and a second-channel message, then the same with one channel blocked.

Paste both runs here when done. Phase 2 is not done until then.

## Gaps

- E2 real 24 h soak: not run; after the install.
- E7 real 30 min: not waited for.
