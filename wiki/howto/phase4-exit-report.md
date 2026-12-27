# Phase 4 exit report: runner exit scenarios (#1728)
<!-- Index: Phase 4 exit report: runner exit scenarios (#1728) || pasted runs of the five Phase 4 exit scenarios on the stub and the real hub, and three live checks waiting for the manager (#2116) -->

Step 13 of wiki/plans/rebuild-phase-4.md, run on a dev clone (not the live host) by worker claude5 on 2026-12-22. Scenarios are defined in the plan section "How each exit test runs on the harness". How to run them: wiki/howto/run-a-task-through-the-runner.md. Model: wiki/howto/phase7-exit-report.md. No code was changed.

Commands are shortened: run-scenario is tests/harness/run-scenario. Each run used `nice -n 10`, one after another. Output is the last lines of each run (the rest are more `ok:` lines).

## Summary

|#| Scenario | Stub | Hub |
|-|----------|------|-----|
|1| runner-three-runs | PASS | PASS |
|2| runner-kill-9 | PASS | PASS |
|3| hooks-shadow | PASS | PASS |
|4| manual-session | PASS | PASS |
|5| banner-bell | PASS | PASS |
|C1-C3| live checks | - | PASS (gsu run 20261226-193157, QUEUE-RESULT 2128 ok) |

All ten runs exited 0 (not 77, so none was skipped).

## 1. runner-three-runs

```
$ run-scenario --target hub \
    runner-three-runs
ok: brief of run 2 holds the
  summary of run 1
ok: brief of run 3 holds the
  summary of run 2
ok: claims and ends alternate:
  no run overlapped another
ok: the lease is released
exit=0
```

The stub run ended with the same lines, plus: the task is `done` after run 3, a fourth pass finds nothing, attempt stays 1, three handoffs kept.

## 2. runner-kill-9

```
$ run-scenario --target hub \
    runner-kill-9
ok: attempts recorded 1, 2, 3
  (no fourth)
ok: one run.died case, raised once
ok: the stand-in receiver exits 0
ok: the spool shows run.died once
exit=0
```

Stub run: the same final lines, and "one lease.expired per dead lease, none extra".

## 3. hooks-shadow

```
$ run-scenario --target hub \
    hooks-shadow
ok
exit=0
```

## 4. manual-session

```
$ run-scenario --target hub \
    manual-session
run 1 ok (hub)
run 2 ok (mirror)
run 3 ok (none)
exit=0
```

Run 2 on the real hub: the scenario writes the mirror with the real clock code (`modules/clock/tick.py`, `HUB_MIRROR`), then SIGKILLs the hub and moves the clock 7 min; it checks "Source: mirror, 7 min old". So the plan's step 13 ask (real mirror, real hub stopped) is met.

## 5. banner-bell

```
$ run-scenario --target hub \
    banner-bell
banner ok
bell once ok
exit=0
```

## Live checks for one worker account (done: gsu run 20261226-193157)

Result (#3435): the manager ran the steps of #2128 through gsu on 2026-12-26 as run 20261226-193157. The run printed `QUEUE-RESULT 2128 ok`, which the queue prints only when the installer, the hub socket check and `tests/live/check-worker-live.sh claude2` all passed, so C1, C2 and C3 below passed for claude2. The per-check ok lines stayed in the gsu run log and are not pasted here. The steps file was retired once applied (#2994).

Phase 4 exit (wiki/plans/rebuild-phase-4.md, Scope and exit): met. The five exit scenarios pass on the stub and the hub (table above) and the live worker-account check passed; no exit item is open. Installing the runner units is a separate manager step and is not an exit item.

The checks could not be proven in the harness or by a worker: this account has no sudo (`sudo: a password is required`), so `tools/as-worker` cannot run. As a worker shell here, `systemd-run --user --scope -q /usr/bin/true` exits 1 (`$DBUS_SESSION_BUS_ADDRESS and $XDG_RUNTIME_DIR not defined`); that is a non-login shell, not the answer for the account. Commands are in wiki/howto/run-a-task-through-the-runner.md section 2. Step id `2116-live`, a worker such as claude2.

- C1: sudo strips the environment.
  - Run: `tools/as-worker claude2 2116-live env`
  - Expect: `CLAUDE_ROLE`, `RUN_ID`, `HUB_SOCKET`, `RUN_DIR` only when passed as `env VAR=... cmd`.
  - Owner: manager (needs gsu)
  - State: passed in gsu run 20261226-193157 (check: tests/live/check-worker-live.sh claude2)
- C2: linger for a user manager.
  - Run: `tools/as-worker claude2 2116-live systemd-run --user --scope true`
  - Expect: exit 0. If not, the account needs linger (a host change, server-changelog row); fallback `ulimit -v` plus `timeout` stays the default (plan, risks).
  - Owner: manager (needs sudo and a changelog row)
  - State: passed in gsu run 20261226-193157 (check: tests/live/check-worker-live.sh claude2)
- C3: socket permissions.
  - Check: hub socket and RUN_DIR readable and writable by both accounts (`ls -ld`, then `tools/as-worker claude2 2116-live test -w PATH`). Also the worker's user manager: the Groups: line of `/proc/PID/status` for the MainPID of `user@UID.service` must list the claude-hub gid; a running manager keeps its old groups after usermod (#2553, ADR 0192).
  - Owner: manager (needs gsu; a mode change is a host change)
  - State: passed in gsu run 20261226-193157 (check: tests/live/check-worker-live.sh claude2)

## Runner unit tests

Run on 2026-12-22 (#2140), host load about 3-4, each file alone: `timeout 120 python3 -I tests/runner/FILE`. The files are written to run one by one this way; the header of each says so.

```
file                    rc time tests
test_bell_met_deadline 0 0.1s 3
test_brief 0 0.1s 10
test_dispatch 0 6.0s 11
test_limiter 0 0.6s 17
test_outbox 0 0.4s 8
test_outcome 0 4.5s 11
test_run_task 0 8.4s 12
test_session_brief 0 1.8s 10
```

All 8 pass. Whole directory, one file after another: 14 s (under the 6 min goal).

Cause of the earlier "did not finish in 6 min": not reproduced; no file hangs. The three slowest files (run_task 8 s, dispatch 6 s, outcome 4 s) start real child processes and a stub socket server, plus a few short sleeps (0.5 s waits in test_dispatch and test_run_task; one `sleep 30` stand-in in test_run_task is killed by the test). Nothing needs a fake clock. The likely cause of the overrun is a different way of running them: `python3 -m unittest discover` puts all files in one process, where the files collide (80 tests, 2 failures, 24 errors in 6.6 s here), and a loaded host with several workers adds more. Gap closed (#2238): `tools/run-runner-tests` runs each file in its own process and prints one summary line (exit 1 if any file fails). Run on 2026-12-22: `ok: 8 runner test files passed`.

## Not run

The unit tests under tests/hooks were not part of this card (the exit tests are the scenarios). The tests under tests/runner are in the next section.

Nothing is installed or retired, so no server-changelog row.
