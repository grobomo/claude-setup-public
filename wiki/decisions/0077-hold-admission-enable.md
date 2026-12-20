# 0077: Keep #660 admission in shadow until the estimate is fixed
<!-- Index: 0077: keep admission in shadow until the estimate is fixed (#660) -->

Status: accepted (manager, 2026-12-15). Part of #660 / #636.

## Context
#660 runs RAM admission in shadow mode. Plan: enable it, then
start #663 (VPS RAM autoscale). Shadow rows from 15:32 to 22:00
CST (150 rows): 40 held on RAM, 34 failsafe allows (no PSI before
the reboot), 16 on count, 19 on settle, about 13 on swap-in,
6 on PSI, only 6 "ok" allows. The latest row held with 0 workers
running: "1350 MB free after reserve and ramp-up < 1934".

## Finding
The per-worker estimate is the p95 of `memory.peak` of every user
slice, including the manager (user-1001, 1934 MB) and the admin
user (819 MB). Worker slices peak at 452-565 MB (MemoryMax
600 MB). A peak is also stored on every tick, so long runs
dominate the 200-sample window.

## Options
1. Enable now: would hold nearly every start. Rejected.
2. Raise the reserve or hand-set the estimate: hides the bug.
3. Fix the estimate (worker slices only, one peak per run, cap
   at MemoryMax, drop poisoned state), re-read shadow rows, then
   decide on enabling. Chosen.

## Choice
Option 3: card #702 (worker). #663 stays blocked on #660.
Re-check: 24 h of shadow rows after #702 merges.
