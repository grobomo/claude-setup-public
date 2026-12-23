# Phase 3 pain exit report: E1 to E3 with pasted runs (#2030, part of #1728)
<!-- Index: Phase 3 pain exit report || E1-E3 pasted runs, table, pending user-gated items (#2030) -->

Same kind as phase6-exit-report.md and phase7-exit-report.md. Exit tests are from rebuild-master-plan.md (Phase 3 line) and rebuild-phase-3.md ("Scope and exit"). All runs were made on 2026-12-21 from a worker account, on a fresh branch from origin/main, host-direct on the hub stub, fake clock, no sudo, nothing live touched. Output is pasted as printed; long lines are cut, `pain-responder:` log lines and test-code warnings are dropped.

## Result table

```
test -> result -> command
E1a -> pass -> run-all-scenarios
E1b -> pass -> PAIN_E2E=1 (below)
E2  -> pass -> test_flood.py
E3  -> pass -> test_cap.py
```

Commands (short names):
- run-all-scenarios: `tests/harness/run-all-scenarios --only 'pain-*'`
- test_rca_cases: `PAIN_E2E=1 python3 -I tests/pain/test_rca_cases.py`
- test_flood.py: `python3 -I tests/pain/test_flood.py -v`
- test_cap.py: `python3 -I tests/pain/test_cap.py -v`

## E1: each RCA opens one case, right owner and runbook

The scenarios inject the signal an RCA's sensor would emit, then check kind, owner and runbook against the catalog. They prove the catalog and responder, not that today's live sensors emit that kind (the plan's "E1 limit").

```
$ tests/harness/run-all-scenarios \
    --only 'pain-*'
PASS pain-0001-cursor-stuck 0s
PASS pain-0002-ci-failing 1s
PASS pain-0003-duplicate-post 0s
PASS pain-0004-ci-failing 1s
PASS pain-0005-unchecked-push 0s
PASS pain-0006-state-mismatch 1s
PASS pain-0007-state-mismatch 1s
PASS pain-0008-ci-failing 1s
PASS pain-0009-handoff-missing 0s
PASS pain-0010-store-locked 1s
PASS pain-0011-bad-post 1s
PASS pain-0012-ci-failing 1s
PASS pain-0013-bad-post 1s
PASS pain-0014-state-mismatch 0s
PASS pain-0015-data-wiped 1s
PASS pain-0016-bad-post 1s
PASS pain-0017-bad-post 0s
PASS pain-0018-tool-crash 1s
PASS pain-0019-main-red 1s
PASS pain-0020-tool-crash 1s
PASS pain-0021-idle-with-work 1s
PASS pain-0022-state-mismatch 1s
PASS pain-0023-verdict-invalid 1s
PASS pain-0024-state-mismatch 0s
PASS pain-0025-unread-attachment 1s
PASS pain-0026-guard-refused 1s
PASS pain-0027-stuck-pr 1s
PASS pain-0028-unsaved-work 1s
PASS pain-0029-past-due 1s
PASS pain-0030-verdict-stale 1s
PASS pain-0031-resource-oom 0s
PASS pain-0032-past-due 1s
PASS pain-0033-session-overrun 1s
33 scenarios: 33 pass, 0 fail, 0 skip
```

The PAIN_E2E=1 test (runs every scenario inside it, plus the wrong-owner check: a wrong owner in a catalog copy fails only that RCA's scenario):

```
$ tools/run-pain-e2e
container exec blocked (#1926):
host-direct run
....
--------------------------------
Ran 5 tests in 70.433s

OK
```

Run it with `tools/run-pain-e2e` (#2137). It probes first (`tools/check-container-exec`: one trivial mounted script in podman). Probe ok: container run. Probe blocked (#1926): it prints the fallback line above and runs host-direct. No podman or image: host-direct.

The 5 tests include `test_all_pass`, which asserts "33 scenarios: 33 pass", and the wrong-owner check (only 0009 red). Test of the wrapper: `tests/test_run_pain_e2e.sh` (fake probes: ok -> container, blocked -> fallback line).

Two findings, not hidden:
- CLOSED (#2237): `tests/live/run-pain-scenarios-worker.sh` no longer wants a fixed 32; it derives the count from tests/pain/rca-signals.json. Rerun of `bash tests/test_run_pain_scenarios_worker.sh`, 2026-12-22 (tail):
```
ok: total line
ok: all ok exits 0
ok: wrong count exits 1
ok: 3 RCAs, 3 dirs, no WANT: pass
ok: 4 RCAs, 3 dirs: fails on count
ok: unreadable catalog exits 2
```
- With podman present, that script runs `--container`, and in this worker session every scenario failed with "container cannot exec mounted scripts (#1926)" (seccomp filter from the sudo trace, decision 0040). So the container run is not proven here; the host-direct run above is. Since #2137 the PAIN_E2E run falls back to host-direct on that error instead of 33 failures.

## E2: a flood of 100 signals opens 1 case

```
$ python3 -I \
    tests/pain/test_flood.py -v
(names shortened to fit the phone)
group_needs_same_owner ... ok
inhibition_hub_down ... ok
shape_1_same_fingerprint ... ok
shape_2_100_subjects ... ok
shape_3_storm ... ok

Ran 5 tests in 2.222s

OK
```

Shape 1: 100 signals, one fingerprint. Shape 2: 100 signals, 100 subjects, one groupable kind. Both give 1 case.

## E3: the 3-a-day cap holds

```
$ python3 -I \
    tests/pain/test_cap.py -v
(names shortened to fit the phone)
count_survives_restart ... ok
diagnosis_stops_at_30_min ... ok
no_fix_escalates_once ... ok
three_sent_rest_held ... ok
time_zone_decides_day ... ok

Ran 5 tests in 3.468s

OK
```

## Pending, user-gated

- Live unit install of the pain responder (needs gsu, a manager step): [install-pain-responder.md](install-pain-responder.md). Until then nothing proves the responder on the live hub.
- Live sensors: each sensor is its owning phase's exit test (E1 limit above).
- Container run in a worker account: blocked by #1926.

Source: #2030, #1728, #1965, #1980, #1926, rebuild-phase-3.md.
