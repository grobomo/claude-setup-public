# Phase 5 exit report: move the roles in pairs, X0 to X4 (draft, #1947, part of #1728)
<!-- Index: Report: rebuild Phase 5 exit tests X0-X4 (draft) (#1947) || live runs pending the 3 clean days per pair -->

Status: **draft. Harness runs pass (main 3f704aff, 2026-12-22, #2061; first run 87a806e6, #2002); every live result is pending live run.** The final numbers wait for the 3 clean days of each pair (plan step 18 needs step 17's clean days). The harness scenarios and the measure tool already exist; this page holds the commands and the baseline so the day-11 run only pastes output.

Plan: [rebuild-phase-5.md](../plans/rebuild-phase-5.md), sections "Scope and exit" and "How each exit test runs on the harness first". Runbook for each pair: [move-a-role-pair.md](../howto/move-a-role-pair.md). Baseline: [rebuild-spike-1728.md](rebuild-spike-1728.md), section "Baseline", taken 2026-12-21 (Phase 0 of [rebuild-master-plan.md](../plans/rebuild-master-plan.md)).

| Test | What | Result |
|---|---|---|
| X0 | import = board | harness pass, live pending |
| X1 | replies, reports | harness pass, live pending |
| X2 | review, merges | harness pass, live pending |
| X3 | builds, planning | harness pass, live pending |
| X4 | 4 targets | harness pass, live pending |

## X0: the imported cards match the board

Pass rule: zero cards missing either way, zero field mismatches on open cards (plan, "Design").

```
R=tests/harness/run-all-scenarios
$R --only 'import-*'
V=modules/ingest/verify.py
H=HUB; O=OWNER/REPO
python3 -I $V --socket $H --repo $O
```

- Baseline: none; the board is the only store before Phase 5.
- Harness run: pass (main 3f704aff, 2026-12-22, fake clock). Last lines:

```
PASS import-mid-create 3s
1 scenarios: 1 pass, 0 fail, 0 skip
```

- Live run: pending live run.

## X1: pair 1, replies and reports

Pass rule: shadow gate passes; cut-over switches and switches back within one tick; retired parts gone; 3 clean days.

```
R=tests/harness/run-all-scenarios
$R --only '*-replies'
tools/shadow-report replies
tools/cutover replies new
tools/phase5-measure --clean replies
```

- Baseline: reply time not measured in Phase 0; target reply p95 under 30 min.
- Harness run: pass (main 3f704aff, 2026-12-22, fake clock). Last lines:

```
PASS cutover-replies 4s
PASS shadow-replies 1s
2 scenarios: 2 pass, 0 fail, 0 skip
```

- Live run (shadow, cut-over, switch back, clean-day table): pending live run.

## X2: pair 2, review and OK, merges

Same pass rule as X1.

```
R=tests/harness/run-all-scenarios
$R --only '*-review*'
tools/shadow-report review
tools/cutover review new
tools/phase5-measure --clean review
```

- Baseline: PR opened to merged median 22 min, 90th percentile 441 min (proxy; Queued to merged unknown); 17 open PRs, median age 7.4 h. Target OK to merged p95 under 60 min.
- Harness run: pass (main 3f704aff, 2026-12-22, fake clock). Last lines:

```
PASS cutover-review 5s
PASS shadow-review 1s
PASS shadow-review-merge 1s
3 scenarios: 3 pass, 0 fail, 0 skip
```

- Live run: pending live run.

## X3: pair 3, builds and planning

Same pass rule as X1.

```
R=tests/harness/run-all-scenarios
$R --only '*-builds'
tools/shadow-report builds
tools/cutover builds new
tools/phase5-measure --clean builds
```

- Baseline: about 190 PRs merged per day (full days 12-16 to 12-20); busy % about 17 % for one worker, fleet-wide unknown.
- Harness run: pass (main 3f704aff, 2026-12-22, fake clock). Last lines:

```
PASS cutover-builds 5s
PASS shadow-builds 0s
2 scenarios: 2 pass, 0 fail, 0 skip
```

- Live run: pending live run.

## X4: the four targets hold on the last day

Nearest-rank p95 over the last 24 h; under 20 samples is "too few samples", never a pass (tested in `tests/phase5/test_metrics.py`).

```
R=tests/harness/run-all-scenarios
$R --only measure-targets
tools/phase5-measure --targets
```

| Target | Base | Live |
|---|---|---|
| reply p95<30m | ? | pending |
| merge p95<60m | p90 441m | pending |
| busy>=80% | ~17% | pending |
| user item<60m | ? | pending |

- Harness run: pass (main 3f704aff, 2026-12-22, fake clock). Last lines:

```
PASS measure-targets 1s
1 scenarios: 1 pass, 0 fail, 0 skip
```

- Live run: pending live run.

## Unit tests: tests/phase5

All 9 files pass on main 3f704aff (2026-12-22), each `python3 -I tests/phase5/test_NAME.py` ends `OK`: builds_shadow, ledger, metrics, replies_live_map, replies_live, replies_shadow, reports_shadow, review_shadow, verdict_mirror.

## Still open

- All live runs: after each pair's 3 clean days (plan step 18, day 11).
- The baseline gaps (fleet busy %, reply time) close with the manager's `tools/measure-worker-busy` run (spike report, "Data gaps" item 3).
- Post this report on #1728 when the live rows are filled.
