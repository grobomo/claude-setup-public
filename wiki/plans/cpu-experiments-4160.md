# Plan: CPU experiments (#4160)
<!-- Index: Plan: CPU experiments (#4160) || building, step 1 is the measure tool -->

Status: building. Step 1 (#4185) is `tools/measure-cpu-load`; baseline measured (#4541), method a measured (#4647), method b next. Idle workers wait for CPU (2 CPUs, load 8.7, PSI cpu some avg300 72, sys time 35-47 percent, swap nearly full, many short gh and python3 processes). We test four methods one at a time, so windows do not overlap, each as its own card after the numbers exist.

## Methods

- a: fewer gh calls
- b: fewer every-minute timers and python hooks
- c: CPUWeight / nice for background units
- d: router gate on PSI instead of 4 x CPUs load

## How to measure

Run `tools/measure-cpu-load 600 LABEL` before and after each method, same time of day. It prints a table and appends a row to `$HOME/.local/state/claude-setup/cpu-experiments.csv`. Exec counts come from a /proc scan every 0.5 s, so processes shorter than that are missed: read counts as a lower bound, compare only between windows.

## Results table (fill in per method)

| m | window | before | after | kept |
|---|---|---|---|---|
| base | 2x600s | see below | - | - |
| a | 600s 12:49 | 2421-2590 gh | 1453 gh | yes |
| b | | | | |
| c | | | | |
| d | | | | |

### Baseline (#4541, 2026-12-31)

```
run       1        2
start     03:43    03:54
sys%      22.5     16.7
psi300    66->51   50->36
comms-app 234.6s   422.0s
next cg   47.0s    91.5s
gh new    2590     2421
python3   1263     732
```

CSV rows (cpu-experiments.csv):

```
2026-12-31T03:53:20,baseline-1,600,
2,3.12,22.5,68.34,22.95,66.2,50.98,
...comms-app.service,234.6,gh,2590
2026-12-31T04:03:32,baseline-2,600,
2,2.70,16.7,20.8,19.9,49.8,36.08,
...comms-app.service,422.0,gh,2421
```

(Rows split at commas for 38 columns; the cgroup path is cut to its last part.) Both runs are 11 min apart, not at different hours: one worker run cannot wait hours. Cause chain: wiki/rca/0121-cpu-wait-idle-workers.md.

### Method a: fewer gh calls (#4647)

Change: #4508 and #4536 (tools/measure-worker-busy reads labels from the board copy, then one batched `gh issue list`, not one `gh issue view` per card). It landed at 03:46, during the baseline, so no new code here. Kept output: the `after-a` row of `$HOME/.local/state/claude-setup/cpu-experiments.csv` (2026-12-31T12:59:38) and the table below.

```
run       after-a
start     12:49
load1     5.58
sys%      29.6
psi300    67.2->68.3
comms-app not in top 10
top cg    worker run 269.0s
gh new    1453
python3   3461
```

Outcome: kept. New gh processes fell 40-44 percent (2421-2590 to 1453) and comms-app.service left the top 10 cgroups (was 234-422 s). Host pressure did not fall: PSI avg300 stayed at 67-68 and sys% rose to 29.6, because worker runs (one 269 s) and python3 (3461 new) now lead. Caveat: not the same time of day (baseline 03:43, after-a 12:49, busier). Next, the second-largest source: method b.

Method b card (the manager files it): "dl-6aac29ca: Measure CPU method b (fewer every-minute timers and python hooks) and fill row b (part of #4160)". python3 is now the top new process (3461 per 10 min).

### Ranking by the numbers

1. a (fewer gh calls): run first. gh is the top new process in both runs (2421-2590 per 10 min), and a 10 s parent sample put 71 of 73 gh under comms-app.service, from `measure-worker-busy --causes` doing `gh issue view N --json labels` per card. One function, the largest cgroup (20-35 percent of the host).
2. b (fewer timers, python hooks): python3 is second (732-1263), spread over many units; smaller and less focused.
3. c (CPUWeight / nice): shares CPU but does not remove work; comms-app is interactive, so lowering it would slow the app the user reads.
4. d (PSI gate): changes who waits, not how much work there is; measure after a.

Columns to compare: sys%, PSI avg10/avg300, top cgroup seconds, top new-process counts.

## Research (rule 7)

Reddit: not checked (no access; blocked). Stack Exchange: searched once, no direct thread found (unchecked).

- Kernel PSI doc: https://docs.kernel.org/accounting/psi.html (PSI measures lost time, with 10/60/300 s windows; load average counts tasks)
- systemd pressure handling: https://systemd.io/PRESSURE (services can defer background work under CPU pressure)
- man systemd.resource-control: CPUWeight, CPUQuota (not yet read in full; method c reads it first)

## Phases

1. Build tools/measure-cpu-load (#4185, this card).
2. Run each of the four methods as its own card, one at a time, and fill the results table.
