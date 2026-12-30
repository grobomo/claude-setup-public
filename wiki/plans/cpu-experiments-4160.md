# Plan: CPU experiments (#4160)
<!-- Index: Plan: CPU experiments (#4160) || building, step 1 is the measure tool -->

Status: building. Step 1 (#4185) is `tools/measure-cpu-load`. Idle workers wait for CPU (2 CPUs, load 8.7, PSI cpu some avg300 72, sys time 35-47 percent, swap nearly full, many short gh and python3 processes). We test four methods one at a time, so windows do not overlap, each as its own card after the numbers exist.

## Methods

- a: fewer gh calls
- b: fewer every-minute timers and python hooks
- c: CPUWeight / nice for background units
- d: router gate on PSI instead of 4 x CPUs load

## How to measure

Run `tools/measure-cpu-load 600 LABEL` before and after each method, same time of day. It prints a table and appends a row to `$HOME/.local/state/claude-setup/cpu-experiments.csv`. Exec counts come from a /proc scan every 0.5 s, so processes shorter than that are missed: read counts as a lower bound, compare only between windows.

## Results table (fill in per method)

| method | window | before | after | kept? |
|--------|--------|--------|-------|-------|
| a | | | | |
| b | | | | |
| c | | | | |
| d | | | | |

Columns to compare: sys%, PSI avg10/avg300, top cgroup seconds, top new-process counts.

## Research (rule 7)

Reddit: not checked (no access; blocked). Stack Exchange: searched once, no direct thread found (unchecked).

- Kernel PSI doc: https://docs.kernel.org/accounting/psi.html (PSI measures lost time, with 10/60/300 s windows; load average counts tasks)
- systemd pressure handling: https://systemd.io/PRESSURE (services can defer background work under CPU pressure)
- man systemd.resource-control: CPUWeight, CPUQuota (not yet read in full; method c reads it first)

## Phases

1. Build tools/measure-cpu-load (#4185, this card).
2. Run each of the four methods as its own card, one at a time, and fill the results table.
