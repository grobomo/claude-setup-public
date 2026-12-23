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

The default target is the stub. The
plan also wants the scenario to fail
on a mutated expiry. Rerun (#2248),
one at a time under nice, with
tools/run-mutation (mutates a temp
copy). The mutant moves the clock
back, so no lease ever expires.

```
$ run-mutation modules/hub/routes.py \
    "expires_at <= ?" \
    "expires_at <= ? - 999999999" \
    -- run-scenario --target hub \
    lease-expires
CAUGHT
  FAIL: expect 1: GET /tasks/{t.id}
$ run-mutation \
    modules/hub/stub/hub-stub.py \
    'if ls["expires_at"] <= now:' \
    'if ls["expires_at"] <= now
       - 999999999:' \
    -- run-scenario lease-expires
CAUGHT
  FAIL: expect 1: GET /tasks/{t.id}
```

(The stub mutant is one line in the
real command.) Each mutant fails only
its own target: the stub mutant with
--target hub, and the hub mutant on
the stub, both print NOT CAUGHT (ok:
all steps and checks passed). The
unmutated runs above pass on both
targets.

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
   Rerun: wiki/reports/phase1-mutation-rerun.md (#2231): 3 of 4 mutants caught, the read-then-write claim survives test_claim_race.py; 10 of 10 claim runs pass, 60 to 75 s.
4. CLOSED (#2245): `systemd-analyze verify` of the hub unit was not run (step 7 item, no sudo-free proof here). Now proven without sudo: tests/test_install_hub.sh runs it on modules/hub/claude-hub.service. Passing run, 2026-12-22, main 7acc5d5d, `bash tests/test_install_hub.sh` (tail):

```
ok: systemd-analyze verify clean ()
ok: socket 0660
ok: socket group is the hub's group
ok: own token accepted
ok: unknown token 401
ok: contract tests on unit-style
    hub (rc 0)
PASS
```
5. The plan's open questions (handoff as journal entry; 8 workers x 1000 claims in CI) are not answered in the repo.
Gap 5 part 1 CLOSED (#2265): handoff as journal entry is answered in [decision 0183](../decisions/0183-phase1-handoff-as-journal-entry.md). The 8 workers x 1000 claims CI question stays open.

## Open items

- Manager: confirm the handoff-as-journal-entry proposal on #1728.
- Manager: decide on gap 1 (65 s claim race).
- Manager (needs gsu): hub system user and unit install; not part of these tests.
- Worker, new card: rerun the mutation checks and 10x claim race, add `old-model` for lease-expires.

## Update 2026-12-22 (#2122)

Decisions: wiki/decisions/0175-phase1-exit-gaps.md (gap 1 accepted, handoff as journal entry, both claim-race parts stay local).

### 1. Claim race, 10 runs in a row

On main plus this PR (no hub change), one after another under `nice -n 10`. Load is /proc/loadavg (1, 5, 15 min) just before each run.

```
run load(1/5/15)    time
 1  2.03 2.39 2.94  12.376s
 2  3.28 2.65 3.01  12.224s
 3  4.00 2.83 3.07  13.403s
 4  5.44 3.21 3.19  11.197s
 5  5.76 3.35 3.24  13.623s
 6  5.50 3.41 3.26  11.922s
 7  6.49 3.74 3.37  12.350s
 8  6.78 3.89 3.42  12.164s
 9  6.97 4.03 3.47  12.021s
10  7.45 4.27 3.56  12.511s
```

Each run printed "Ran 3 tests in N s" and OK. Median 12.29 s, under the 30 s mark, even with load rising to 7.4 (other workers). No tuning needed.

### 2. Mutation checks, rerun

With tools/run-mutation (a temp copy; the tree is not touched).

- Event skipped (store.py event INSERT made a SELECT), test_claim_race.py: `CAUGHT`
- `synchronous=OFF` (store.py), test_crash_safety.sh: `CAUGHT` / `FAIL: synchronous is not FULL`
- Plain file copy instead of the backup API (backup.py), test_backup_restore.sh: `CAUGHT`
- Read-then-write claim: the state read through the reader connection BEFORE the write lock, the in-lock check removed, test_claim_race.py: `NOT CAUGHT` (Ran 3 tests in 19.491s, OK).

New gap: the original check (PR #1589) only removed the state check (caught), and said a read outside the lock was not tried. A true read-outside-lock claim passes the test: the read and the commit are so fast that the 1000 threads did not overlap in that window. The hub is not affected (its check is inside the lock and the transaction), but the test cannot prove that. A try with a 50 ms sleep in the window ran too long (over 6 min) and was stopped. Follow-up done (#2129): tests/hub/test_claim_window.py patches the store read from the test so two claims both read before either writes; this mutant is `CAUGHT` there (0.2 s), while test_claim_race.py still says `NOT CAUGHT`.

### 3. lease-expires old model

New tests/harness/scenarios/lease-expires/old-model/model.py: a claim is freed only by a sweep at a tick (`POST /_expire`), not on every call.

```
--target old-model: FAIL: expect 1:
  GET /tasks/{t.id} ... "claimed"
  ..., wanted {"state": "ready"}
  exit=1
--target hub:  ok, exit=0
--target stub: ok, exit=0
```

Mutation: `LAZY = False` -> `LAZY = True` (the old model expires on every call, like the hub): `NOT CAUGHT`, the scenario passes. So the scenario checks lazy expiry.

### 4. systemd-analyze verify (no sudo)

```
$ systemd-analyze verify \
    modules/hub/claude-hub.service
(no output)
exit=0
```

Only root, or the real install, can check: `User=`/`Group=claude-hub` (the user exists here, but verify does not check it runs as that user), `ExecStart=` under /opt/claude-setup (the install path), `StateDirectory=` and `StateDirectoryMode=0700` (made by systemd at start), and the `%t`/`%S`/`%E` paths of the system manager.
