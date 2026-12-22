# Phase 1 exit report: hub and harness (#1953, part of #1728)
<!-- Index: Report: rebuild Phase 1 exit tests with pasted runs (#1953) || container path passes in the manager account, fails in worker sessions (#1926) -->

Status: every Phase 1 exit test passes host-direct on the stub and the real hub. **The podman (container) path passes in the manager account (no seccomp filter) and fails in worker sessions (seccomp filter from sudo log_subcmds, #1926).**

Plan: wiki/plans/rebuild-phase-1.md, sections "Scope and exit" and "How each exit test runs". All runs below were made on 2026-12-21 on a fresh checkout of main (commit 10358383), host-direct, on the fake clock. Output is pasted as printed; only the last lines are kept.

| Test | What | Result |
|---|---|---|
| E1 | contract tests on the stub | pass |
| E2 | lease scenario on the skeleton | pass host-direct; podman passes in manager account, fails in worker sessions (#1926) |
| E3 | contract tests on the real hub | pass |
| E4 | first RCA scenarios | pass on hub, fail on old model |
| E5 | 1000 parallel claims | pass |
| E6 | kill -9 during writes | pass |
| E7 | backup-restore drill | pass |
| E8 | draft unit lints | pass |

## E1: contract tests, stub

`python3 -I tests/hub/test_contract.py --target stub`:

```
Ran 25 tests in 0.600s

OK
```

## E2: lease-expires on the skeleton

`tests/harness/run-scenario --target stub lease-expires` and `--target hub` (host-direct; same output, exit 0 each):

```
ok: all steps and checks passed
```

Container path in a worker session, `tests/harness/run-scenario --container NAME`, rerun 2026-12-22 on main (commit a1b9869d) in a worker session, for `lease-expires`, `rca-0009-handoff-lost` and `rca-0014-many-writers`. All three print the same and exit 1 before any step:

```
  {
    "msg": "exec container process
  (missing dynamic library?)
  `/probe/probe`: No such file or
  directory",
    "level": "error",
  }
  cause: this session runs under a
  seccomp filter (sudo log_subcmds,
  decision 0040); see #1926 for
  the fix.
FAIL: container cannot exec mounted
  scripts (#1926)
exit 1
```

Cause: grep Seccomp /proc/self/status shows Seccomp: 2 and Seccomp_filters: 1 here. The #2008 and #2014 fixes (git in the image) are not the blocker; the probe tools/check-container-exec fails first, on a script bind-mounted into the container (lesson 1926). The same command passes in an account without the filter: see the pasted run below. Not a worker job: the fix is a sudo/policy change. Host-direct (above) is the plan's stated fallback. Fewer lines are shown than printed; only the last lines are kept, with line breaks added for width.

Container path, manager account (no seccomp filter): 2026-12-22 on main (commit a1b9869d), `Seccomp_filters: 0`. For each of `lease-expires`, `rca-0009-handoff-lost` and `rca-0014-many-writers`, `tests/harness/run-scenario --container NAME` printed:

```
ok check-container-exec: podman runs
  mounted scripts
ok: all steps and checks passed
exit 0
```

## E3: contract tests, real hub

`bash tests/hub/test_contract_hub.sh` (same test file as E1):

```
Ran 25 tests in 0.800s

OK
```

## E4: first RCA scenarios

Each must pass on the hub and fail on its old-model stand-in. `run-scenario --target T NAME`:

```
hub rca-0009-handoff-lost:
ok: all steps and checks passed
old-model rca-0009-handoff-lost:
FAIL: expect 1: GET /journal?task=
  {t.id}: 0 items match {'type':
  'handoff', ...}, wanted 1
hub rca-0014-many-writers:
ok: all steps and checks passed
old-model rca-0014-many-writers:
FAIL: call POST /tasks/{t.id}/claim
  ... HTTP 201 ..., wanted 409
```

Also the whole suite on the hub, `tests/harness/run-all-scenarios --target hub`:

```
66 scenarios: 66 pass, 0 fail, 0 skip
```

## E5: 1000 parallel claims

`python3 -I tests/hub/test_claim_race.py`:

```
Ran 3 tests in 16.161s

OK
```

## E6: kill -9 during writes

`bash tests/hub/test_crash_safety.sh`:

```
last=7506 acked=7490
last=7736 acked=7719
last=8064 acked=8047
PASS: 20 kill -9 rounds
```

## E7: backup-restore drill

`bash tests/hub/test_backup_restore.sh`:

```
ok last_event_id=377
restored last=377 acked_before=345
PASS: backup under load, restore, read
```

## E8: draft unit

`systemd-analyze verify` on a temp copy of `modules/hub/hub.service.draft` named `hub.service` (the tool refuses a `.draft` name): no output, exit 0. Installing the unit is a separate manager step (plan, "Service unit").

## How-to check: one curl example per route family

wiki/howto/use-the-hub-api.md has an example for health/time, tasks, leases, deadlines, pain/cases, messages, verdicts, journal, events, status and `/_expire`. Two contract routes have none; the examples are given here instead of editing the how-to:

`POST /tasks/{id}/hold` (contract v5, #1943; body per the contract file):

```
p /tasks/t-1/hold '{"hold":"x"}'
```

`/_test/advance` and `/_test/reset` are test-mode only (stub, or hub with `--test-mode`); the harness calls them, clients never should:

```
p /_test/advance '{"seconds":900}'
p /_test/reset '{}'
```

## Honest limits

- The plan's "run 10 times in a row" for E5 and the mutations of each step were proven in their own PRs; here each test ran once.
- The hold and `/_test` bodies above were checked against the schemas `HoldReq` and `TestAdvance` in `modules/hub/contract/hub-api.json`, not run.
