# 0090: Swap-in holds a start only with a PSI stall (#945, part of #912)
<!-- Index: 0090: swap-in holds a start only with a PSI stall (#945) || proposed -->

Status: accepted 2026-12-26 (#3402 backlog sweep: main implements it, tools/route_admission.py:18); was proposed.

## Context
The admission gate (#660) held a start when swap-in reached 200 pages/min (#941 made it a rate). Manager data after #941 (router history, 379 samples): swap-in p10 8, p50 1541, p90 30278 pages/min. The limit tripped on 250 of 379; 226 of those had 1 GB or more free. Swap traffic alone, with RAM free, is the kernel moving cold pages, not pressure.

## Options
1. Raise the swap-in limit. Fails: p50 is 1541, any number is a guess that drifts with the workload.
2. Drop the swap-in rule. Fails: the gate would lose a signal for real thrashing.
3. Hold on swap-in only when PSI memory "some" avg60 shows stalls too (new `SWAPIN_PSI_MIN`, 1.0 percent).

## Choice
Option 3: swap-in rate >= `swapin_max` AND PSI some avg60 >= `swapin_psi_min`. PSI measures time tasks actually waited for memory, which is the harm; systemd-oomd also acts on PSI (man systemd-oomd.service). A missing "some" number counts as a stall (old, safe rule).

## Why
- Matches the data: most trips happened with plenty of free RAM.
- Keeps the signal for real thrashing, where swap-in and stalls rise together.
- `tools/report-admission-shadow --what-if swapin_psi_min=N` replays it. Old holds carry no stall number, so it reads the nearest memory-pressure row; with neither, the hold stays (an upper bound).

## Undo
Set `swapin_psi_min` to 0 (rule is swap-in alone again) or revert the PR.

## Limits
1.0 is a first guess; tune with the what-if report on the real log. The full avg60 rule (`psi_max`) is unchanged.
