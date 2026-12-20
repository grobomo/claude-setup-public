# 0128: the P0 split cap is a rolling window, not a lifetime count
<!-- Index: 0128 The P0 split cap is a rolling window, not a lifetime count -->
Topics: workers

Status: accepted, 2026-12-19 (card #1525, manager decision for P0 #1420, from #1517). It extends the #556 split design; it edits no accepted record.

## Context
`SPLIT_MAX = 3` in tools/route-cards-to-workers counted every split run of a P0 key ever. P0 #1420 used its 3 runs within 35 minutes (the first was empty, the #1514/#1517 bug). After that the router printed "3 runs for this P0 already; no more" every tick, two workers sat 60 of 60 minutes in p0-standby, and nothing told the manager.

## Options
1. Keep the lifetime cap.
2. Raise the lifetime cap.
3. Count only runs started in a rolling window.

## Choice
Option 3: at most `SPLIT_MAX` (3) runs per P0 key per `ROUTE_SPLIT_WINDOW` seconds (default 7200). When the cap blocks while a worker waits in p0-standby, the router queues one secretary p0 item per window: "P0 #N: split cap reached; write P0 cards".

## Why
The cap exists to stop runaway splits; a window still does that (at most 3 runs per 2 h) but never starves a long P0. The p0 item makes a blocked cap visible instead of silent. Option 2 only delays the same starvation.
