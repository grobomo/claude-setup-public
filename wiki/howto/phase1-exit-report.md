# Phase 1 exit report: hub exit tests (#1728)
<!-- Index: Phase 1 exit report: hub exit tests (#1728) || pasted runs of the six Phase 1 exit tests, gaps and open items (#2114) -->

Section "How each exit test runs" of wiki/plans/rebuild-phase-1.md, run on a dev clone (not the live host) by worker claude5 on 2026-12-22. Each test ran once, one after another under `nice -n 10`. Model: wiki/howto/phase7-exit-report.md. Client how-to: wiki/howto/use-the-hub-api.md. No code was changed.

## Summary

- E1 contract tests, stub then hub: PASS (25 tests each)
- E2 lease expires, on the hub: PASS (on the stub: PASS)
- E3 two RCA scenarios, pass on hub, fail on old model: PASS
- E4 1000 parallel claims: PASS
- E5 kill -9 during writes, 20 rounds: PASS
- E6 backup-restore drill: PASS
- Not shown here: the mutation checks and "10 runs in a row" of the step cards (see Gaps).

Commands are shortened: run-scenario is tests/harness/run-scenario; the other tests are in tests/hub/. Output is cut to the last lines.

## E1 contract tests

```
$ python3 -I \
    test_contract.py --target stub
Ran 25 tests in 1.076s
OK
$ python3 -I \
    test_contract.py --target hub
Ran 25 tests in 1.765s
OK
```

Same file, both servers.

## E2 lease expires

```
$ run-scenario lease-expires
ok: all steps and checks passed
$ run-scenario --target hub \
    lease-expires
ok: all steps and checks passed
```

The default target is the stub. The plan also wants the scenario to fail on a mutated expiry; that mutation was not rerun here.

## E3 first RCA scenarios (0009 handoff lost, 0014 many writers)

```
$ run-scenario --target hub \
    rca-0009-handoff-lost
ok: all steps and checks passed
$ run-scenario --target old-model \
    rca-0009-handoff-lost
FAIL: expect 1: GET /journal?
 task={t.id}: 0 items match
 {'type': 'handoff',
 'body': {'next': 'resume'}},
 wanted 1
(exit 1)
$ run-scenario --target hub \
    rca-0014-many-writers
ok: all steps and checks passed
$ run-scenario --target old-model \
    rca-0014-many-writers
FAIL: call POST
 /tasks/{t.id}/claim as=secretary
 status=409: HTTP 201 {...},
 wanted 409
(exit 1)
```

Each passes on the hub and fails on its old-model stand-in, as planned.

## E4 1000 parallel claims

```
$ python3 -I \
    test_claim_race.py
...
Ran 3 tests in 64.509s
OK
```

One lease and 999 times 409 for one task; 1000 tasks with 8 workers each have one winner; a retried key gets the saved answer. It took 65 s on this small host, over the plan's 30 s tune-before-Phase-4 mark (see Gaps).

## E5 kill -9 during writes

```
$ bash test_crash_safety.sh
last=3876 acked=3861
PASS: 20 kill -9 rounds
```

13 s.

## E6 backup-restore drill

```
$ bash test_backup_restore.sh
ok last_event_id=435
restored last=435 acked_before=369
PASS: backup under load, restore, read
```

## Gaps found (not fixed here)

1. Claim race took 65 s, above the 30 s mark in the plan's risks. The host has about 1 GB RAM and shared load, so it may be the host. Decide: accept, or tune before Phase 4.
2. `lease-expires` has no `old-model/`, so `--target old-model` skips (exit 77). Its "fails on a mutated expiry" proof lives in the step 2 card, not in this run.
3. Not rerun: the mutation checks (event skipped, read-then-write claim, `synchronous=OFF`, plain file copy) and the 10 claim runs in a row. Each ran once.
4. `systemd-analyze verify` of the hub unit was not run (step 7 item, no sudo-free proof here).
5. The plan's open questions (handoff as journal entry; 8 workers x 1000 claims in CI) are not answered in the repo.

## Open items

- Manager: confirm the handoff-as-journal-entry proposal on #1728.
- Manager: decide on gap 1 (65 s claim race).
- Manager (needs gsu): hub system user and unit install; not part of these tests.
- Worker, new card: rerun the mutation checks and 10x claim race, add `old-model` for lease-expires.
