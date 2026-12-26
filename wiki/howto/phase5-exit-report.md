# Phase 5 exit report: measure targets (draft, #2117)
<!-- Index: Phase 5 exit report: measure targets (draft) (#2117) || pasted fixture runs of phase5-measure --targets; real-host numbers wait for the measure day -->

Draft of the exit report that plan wiki/plans/rebuild-phase-5.md (section "Measure day and the exit report") puts on #1728. Run on a dev clone (not the live host) by worker claude2 on 2026-12-22, main a0809205. Model: wiki/howto/phase7-exit-report.md. No code was changed. The per-test commands and harness results are in wiki/reports/rebuild-phase-5.md; this page holds the measured numbers.

## Summary

- Fixture run, all targets: PASS
- Too-few-samples rule: shown, exit 1
  (not a pass)
- 24 h real-host numbers: waiting for
  the measure day, owner: manager
- Clean-day tables (replies, review,
  builds): waiting for the measure
  day, owner: manager
- Post on #1728: owner: manager

## Fixture

The seeded log from tests/phase5/gen_seed.py (`three_days()`), the same one the `measure-targets` scenario uses. The window is its first day: `--now 1700086400` ends it, so the 24 h before hold one seeded day (20 replies, 20 merges, 3 slots busy 2 h while a task was ready, one user item waiting 600 s). The second file is the same log with replies 12 to 19 removed, so reply has 12 samples.

## Run 1: full fixture

```
$ M=tools/phase5-measure
$ $M --targets --events clean.jsonl \
    --now 1700086400
reply: p95=1140 s (n=20) target
< 1800 s: ok
ok-to-merged: p95=1900 s (n=20)
target < 3600 s: ok
busy: 100.0% over 7200 ready s,
target >= 80%: ok
oldest user item: 600 s, target
< 3600 s: ok
exit 0
```

Each number is the one gen_seed.py documents (nearest-rank p95 of 60..1200 s is 1140 s, of 100..2000 s is 1900 s). Output lines are wrapped for the phone.

## Run 2: too few samples

```
$ $M --targets --events few.jsonl \
    --now 1700086400
reply: too few samples (n=12,
max=720)
ok-to-merged: p95=1900 s (n=20)
target < 3600 s: ok
busy: 100.0% over 7200 ready s,
target >= 80%: ok
oldest user item: 600 s, target
< 3600 s: ok
exit 1
```

Under 20 samples the tool prints no p95 and no "ok": it prints the count and the maximum, counts it as a failed target, and exits 1. Read a "too few samples" line on the measure day as **not passed**: the day has too little traffic to judge, so it is re-measured on a busier day, not reported as a pass.

## Measure day: targets (waiting)

Owner of every row: the manager, on the measure day (plan step 18, day 11). Baseline: wiki/reports/rebuild-spike-1728.md, section "Baseline" (Phase 0, 2026-12-21).

| Target | Base | Live |
|---|---|---|
| reply p95<30m | p95 65m (54 replies, 168 h to 2026-12-26) | waiting |
| merge p95<60m | p90 441m | waiting |
| busy>=80% | ~17% | waiting |
| user item<60m | 0 waiting (2026-12-26) | waiting |

Reply and user item Base: `tools/measure-reply-wait --hours 168`, run 2026-12-26 over the 168 h window ending then (54 replies, p95 64.8 min). "0 waiting" means no user comment was unanswered at run time, not too few samples.

The merge base is PR opened to merged (a proxy), the busy base is one worker only; both are explained in the baseline report. Real output of `tools/phase5-measure --targets`, run read-only on a worker clone of main on 2026-12-22 (#2239), unwrapped:

```
$ tools/phase5-measure --targets
phase5-measure: no events file
  (run tools/phase5-export-events)
exit 1
```

The tool printed the path on one line (a state dir under the user home, left out here); it is split in two for 38 columns. A worker clone has no hub socket and no events file, so no target number exists: every Live cell stays waiting. The manager runs `tools/phase5-export-events` on the live host, then this command, and pastes that output instead.

Baseline cells still '?': reply p95<30m and user item<60m. `tools/measure-reply-wait` (#2247) now measures both from card comments (read-only `gh api`). Real run on a worker clone, 2026-12-22, unwrapped:

```
$ tools/measure-reply-wait --hours 168
cannot read OWNER/BOARD: gh rc 1
exit 1
```

Reason the cells stay '?': a worker token cannot read the private board repo (404), so no number exists here. The manager runs `tools/measure-reply-wait --hours 168` on the live host and pastes the two lines ("reply:" and "waiting:") into the Base column. Under 20 samples the tool prints count and max only, never a p95.

- merge (p90 441m) and busy (~17%) have a baseline, but it is a proxy (see the baseline report).

## Clean-day tables (waiting)

Owner: the manager, one run per pair after its 3 clean days: `tools/phase5-measure --clean replies`, then `review`, then `builds`. Each table is the tool's day lines and its last line ("N clean in a row, DONE").

- replies: waiting for the measure day
- review: waiting for the measure day
- builds: waiting for the measure day

## Open items (manager)

- Run the 24 h targets on the real host and paste them above.
- Run and paste the three clean-day tables.
- Fill the "?" baseline cells (reply time, user item age) with `tools/measure-reply-wait --hours 168` (live host; a worker token cannot read the board).
- Post this page with wiki/reports/rebuild-phase-5.md on #1728.
