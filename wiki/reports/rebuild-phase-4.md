# Phase 4 exit report: runner, hooks and manual session on the real hub (#1955, part of #1728)
<!-- Index: Report: rebuild Phase 4 exit tests with pasted runs on the real hub (#1955) || real mirror and brief disagree on field names; worker-account check is a manager step -->

Status: all five exit scenarios pass unchanged on the real hub. **Two items are open: (1) with the mirror written by the real Phase 2 clock code, the session brief loses the user items and the handoff (field-name mismatch, below); (2) the live worker-account check is a manager step, not run.**

Plan: wiki/plans/rebuild-phase-4.md, "How each exit test runs" and step 13. How-to: wiki/howto/run-a-task-through-the-runner.md. All runs on 2026-12-21, fresh checkout of main, host-direct (podman is not installed here), `--target hub` (modules/hub/hub.py, real SQLite store in a temp dir), fake clock. Output is pasted as printed; only the last lines are kept.

| Test | Scenario | Result |
|---|---|---|
| 1 | runner-three-runs | pass |
| 2 | runner-kill-9 | pass |
| 3 | hooks-shadow | pass |
| 4 | manual-session | pass |
| 4b | hub stopped, real mirror | blocker |
| 5 | banner-bell | pass |
| - | worker account | manager step |

## 1. Three runs, one task

`tests/harness/run-scenario --target hub runner-three-runs` (exit 0):

```
ok: a fourth pass finds nothing to run
ok: journal: dispatch, handoff, three
  times
ok: attempt stays 1
ok: three handoffs kept
ok: brief of run 2 holds the summary
  of run 1
ok: brief of run 3 holds the summary
  of run 2
ok: claims and ends alternate: no run
  overlapped another
ok: the lease is released
```

## 2. kill -9

`tests/harness/run-scenario --target hub runner-kill-9` (exit 0):

```
ok: the kill alone expires nothing
ok: the brief of attempt 3 holds the
  failure
ok: after 3 dead attempts the pass
  gives up
ok: one lease.expired per dead lease,
  none extra
ok: attempts recorded 1, 2, 3 (no
  fourth)
ok: one run.died case, raised once
ok: the stand-in receiver exits 0
ok: the spool shows run.died once
```

## 3. Hook policy in shadow mode

`tests/harness/run-scenario --target hub hooks-shadow` (exit 0), first run:

```
Exception ignored in:
  <_io.TextIOWrapper
  name='<stdout>' ...>
BrokenPipeError: [Errno 32]
  Broken pipe
ok
```

A second run printed only `ok`. The BrokenPipe line is noise from a reader closing a pipe early; it did not change the result, but it is flaky output worth a small card. The unit side, `python3 -I tests/hooks/test_policy.py` and `tests/hooks/test_replay.py`:

```
test_policy.py  Ran 9 tests  OK
test_replay.py  OK
```

## 4. Manual session

`tests/harness/run-scenario --target hub manual-session` (exit 0). Run 2 kills the real hub; its mirror file is written by the scenario itself:

```
run 1 ok (hub)
run 2 ok (mirror)
run 3 ok (none)
```

### 4b. Real hub stopped, mirror from the real clock code: blocker

The plan asks to repeat run 2 with the mirror written by Phase 2's real clock code. I ran a throwaway copy of the scenario (not committed) that calls `modules/clock/tick.py` with `HUB_MIRROR` set against the real hub, advances the fake clock 7 min, kills the hub, then runs `modules/runner/session-brief`:

```
== SESSION BRIEF ==
Source: mirror, 7 min old (hub not
  answering; may be stale)

FAIL: output lacks: WAITING FOR
  USER (1)
```

Cause (read from the code): `modules/clock/mirror.py` `read_body` writes the keys `user_waiting` and `journal` (and only `task=clock` entries), while `session-brief` `render` reads `waiting_user` and `newest_journal`. The scenario's hand-written mirror uses the reader's names, so it passes and hides the gap. Effect: with the hub down, a hand-started session sees cases and running tasks but no waiting user items and no last handoff. Source and age are right.

Fix (next card, not done here: this card touches only this report): pick one set of names, change the writer or the reader, and make `manual-session` run 2 write its mirror with `tick.py` so the format is tested, not assumed. The journal part also needs the writer to keep handoffs, not only clock entries.

## 5. Banner and bell

`tests/harness/run-scenario --target hub banner-bell` (exit 0):

```
banner ok
bell once ok
```

## Live worker-account check: manager step

Not run. It needs `tools/as-worker` (sudo), which a worker run may not use. The three checks, each as in wiki/howto/run-a-task-through-the-runner.md section 2:

- Environment passed through as arguments (sudo strips `CLAUDE_ROLE`, `RUN_ID`, `HUB_SOCKET`, `RUN_DIR`): manager step.
- `systemd-run --user --scope` works for the worker account (needs linger; fallback `ulimit -v` plus `timeout`): manager step.
- Hub socket and `RUN_DIR` permissions for both accounts: manager step.

Any host change these need is a manager step with a row in the private server changelog.

## Installed or retired

Nothing. No unit installed, no live hook wired, no old tool, hook or timer edited or retired. No server change, so no changelog row.
