# Phase 3 exit report: the pain responder, E1 to E3 (#1965, part of #1728)
<!-- Index: Report: rebuild Phase 3 exit tests E1-E3 with pasted runs (#1965) || E1 proven host-direct only, podman not installed -->

Status: E1, E2 and E3 pass, and `systemd-analyze verify` is clean on the unit draft. **Open items: the scenarios were run host-direct, not in podman (see "E1 limit"), and nothing is proven against the real hub or the live sensors.**

Plan: [rebuild-phase-3.md](../plans/rebuild-phase-3.md), sections "Exit tests" and "How each exit test runs on the harness". All runs were made on 2026-12-21 on a fresh checkout of main (d71c0285), on the fake clock, with fakes for gh, claude and secretary, against the hub stub. Nothing touched the live system. Output is pasted as printed; warnings about unclosed files in the test code are dropped, the responder's own log lines are dropped, and the checkout path is replaced by REPO, and lines over 38 columns are wrapped by hand (continuation lines are indented). No test failed, so nothing is reported as FAIL.

| Test | What | Result |
|---|---|---|
| E1 | one case, right owner and runbook, for each of the 32 RCAs | pass (host-direct, stub) |
| E2 | flood: three shapes, one runbook run per case, at most 1 user message | pass |
| E3 | daily cap of 3, digest next day, count survives a restart | pass |
| Resilience | kill -9 mid-runbook, restart, one case | pass |
| Unit draft | `systemd-analyze verify` | pass |

## E1: one scenario per RCA

All 32 scenarios `tests/harness/scenarios/pain-*`, then the test that checks them (`PAIN_E2E=1` runs all 32 inside it), including the wrong-owner check (a wrong owner written into a copy of the catalog fails exactly that RCA's scenario and no other).

```
$ tests/harness/run-all-scenarios
  --only 'pain-*'
PASS pain-0001-cursor-stuck 2s
PASS pain-0002-ci-failing 2s
PASS pain-0003-duplicate-post 3s
PASS pain-0004-ci-failing 3s
PASS pain-0005-unchecked-push 3s
PASS pain-0006-state-mismatch 3s
PASS pain-0007-state-mismatch 2s
PASS pain-0008-ci-failing 3s
PASS pain-0009-handoff-missing 5s
PASS pain-0010-store-locked 3s
PASS pain-0011-bad-post 3s
PASS pain-0012-ci-failing 2s
PASS pain-0013-bad-post 3s
PASS pain-0014-state-mismatch 3s
PASS pain-0015-data-wiped 3s
PASS pain-0016-bad-post 2s
PASS pain-0017-bad-post 3s
PASS pain-0018-tool-crash 2s
PASS pain-0019-main-red 3s
PASS pain-0020-tool-crash 2s
PASS pain-0021-idle-with-work 3s
PASS pain-0022-state-mismatch 2s
PASS pain-0023-verdict-invalid 3s
PASS pain-0024-state-mismatch 2s
PASS pain-0025-unread-attachment 2s
PASS pain-0026-guard-refused 2s
PASS pain-0027-stuck-pr 3s
PASS pain-0028-unsaved-work 2s
PASS pain-0029-past-due 3s
PASS pain-0030-verdict-stale 2s
PASS pain-0031-resource-oom 2s
PASS pain-0032-past-due 3s
32 scenarios: 32 pass, 0 fail, 0 skip
```

```
$ PAIN_E2E=1 python3 -I
  tests/pain/test_rca_cases.py -v
test_all_pass
  (__main__.RcaCases.test_all_pass)
  ... ok
test_generated_dirs_are_current (__mai
  n__.RcaCases.test_generated_dirs_are
  _current) ... ok
test_one_scenario_passes (__main__.Rca
  Cases.test_one_scenario_passes) ...
  ok
test_one_scenario_per_rca (__main__.Rc
  aCases.test_one_scenario_per_rca)
  ... ok
ok

--------------------------------------
  --------------------------------
Ran 5 tests in 130.362s

OK

real	2m10.804s
user	0m21.343s
sys	0m7.017s
```

### E1 limit

The scenarios inject the signal the sensor would emit (the table `tests/pain/rca-signals.json`). They therefore do **not** prove that today's sensors emit that signal. A sensor that never calls `pain raise`, or calls it with another kind or fingerprint, passes every scenario here and still opens no case live. Closing that gap is Phase 5's work (wiring each sensor, then the shadow run). Also: podman is not installed on this host, so the container run (`--container`, one container with a 10 min cap) was not made; the 32 ran host-direct in about 2 minutes. The same scenarios run with `--target hub` once the hub is merged (not run here). Per the harness README the `--container` mode is unproven.

## E2: flood and grouping

Three shapes: the same fingerprint 100 times, 100 subjects of one groupable kind, and a storm of cases. Each ends with one runbook run per case and at most one user message. The test also checks that inhibition (`hub_down`) mutes escalation only.

```
$ python3 -I tests/pain/test_flood.py
  -v
test_group_needs_same_owner_family_and
  _a_groupable_kind (__main__.Flood.te
  st_group_needs_same_owner_family_and
  _a_groupable_kind) ... ok
test_inhibition_hub_down_mutes_escalat
  ion_only (__main__.Flood.test_inhibi
  tion_hub_down_mutes_escalation_only)
  ... ok
test_shape_1_same_fingerprint_100_sign
  als_one_case (__main__.Flood.test_sh
  ape_1_same_fingerprint_100_signals_o
  ne_case) ... ok
test_shape_2_100_subjects_one_groupabl
  e_kind_one_case (__main__.Flood.test
  _shape_2_100_subjects_one_groupable_
  kind_one_case) ... ok
test_shape_3_storm_attaches_after_thre
  shold_and_ends_with_one_message (__m
  ain__.Flood.test_shape_3_storm_attac
  hes_after_threshold_and_ends_with_on
  e_message) ...
ok

--------------------------------------
  --------------------------------
Ran 5 tests in 6.999s

OK
```

## E3: the daily cap

5 cases escalate in one fake day: 3 `say` calls and 2 held; past midnight one digest comes first and never a 4th message; the count survives a restart of the responder; diagnosis stops at 30 min on the fake clock.

```
$ python3 -I tests/pain/test_cap.py -v
test_count_survives_a_restart (__main_
  _.Cap.test_count_survives_a_restart)
  ... ok
test_diagnosis_stops_at_30_min_on_the_
  fake_clock (__main__.Cap.test_diagno
  sis_stops_at_30_min_on_the_fake_cloc
  k) ... ok
test_no_fix_escalates_once_and_a_clear
  ed_sensor_closes (__main__.Cap.test_
  no_fix_escalates_once_and_a_cleared_
  sensor_closes) ... ok
test_three_sent_rest_held_digest_first
  _next_day_never_a_4th (__main__.Cap.
  test_three_sent_rest_held_digest_fir
  st_next_day_never_a_4th) ... ok
test_time_zone_decides_the_day (__main
  __.Cap.test_time_zone_decides_the_da
  y) ... ok

--------------------------------------
  --------------------------------
Ran 5 tests in 5.994s

OK
```

## Resilience: kill -9 mid-runbook

```
$ python3 -I
  tests/pain/test_responder.py -v
test_kill_9_mid_runbook_resumes_withou
  t_a_second_case (__main__.Responder.
  test_kill_9_mid_runbook_resumes_with
  out_a_second_case) ... ok
test_repeat_merges (__main__.Responder
  .test_repeat_merges) ...
ok
test_self_pain_opens_no_work (__main__
  .Responder.test_self_pain_opens_no_w
  ork) ... ok
test_signal_opens_one_case_with_owner_
  and_deadline (__main__.Responder.tes
  t_signal_opens_one_case_with_owner_a
  nd_deadline) ...
ok
test_stale_heartbeat_is_seen (__main__
  .Responder.test_stale_heartbeat_is_s
  een) ... ok
test_two_responders_open_one_case (__m
  ain__.Responder.test_two_responders_
  open_one_case) ... ok
test_unknown_kind_goes_to_manager (__m
  ain__.Responder.test_unknown_kind_go
  es_to_manager) ...
ok

--------------------------------------
  --------------------------------
Ran 7 tests in 7.764s

OK
```

## Unit draft

`systemd-analyze` refuses a file that does not end in `.service`, so the draft was copied to a temp directory under that name first (run on the draft path directly it prints `Failed to prepare filename ... Invalid argument`). Installing the unit stays a manager step.

```
$ cp modules/pain/pain-responder.servi
  ce.draft TMP/pain-responder.service
$ systemd-analyze verify
  TMP/pain-responder.service
$ echo $?
0
$ systemd-analyze --version | head -1
systemd 257
  (257-33.el10.alma.2-ga3729bf)
```

## Still open

- Run the 32 in podman once podman is installed here (E1 as the plan words it).
- Run the same scenarios with `--target hub` after Phase 1b.
- Prove each live sensor emits its signal (Phase 5).
