# 0314: End p0-standby borrowing; P0 card supply is the fix (#4453)
<!-- Index: 0314 End P0 borrowing || accepted, supersedes 0254, 0265, 0291; restores the intent of 0188; part of #1728 -->
Topics: board-and-github

Status: accepted 2026-12-30. Supersedes 0254, 0265 and 0291 (and the never-preempt-borrows part of dl-fcb15d8c). Restores the intent of 0188: under a P0, workers do P0 work.

## Context
The user (2026-12-30): "If there's no P0 cards available that's a problem we need to fix, not let workers drift off the P0." Borrowing made the fleet look busy while P0 starved (p0-standby/none-startable: c2 239 min, c3 492, c4 674, c5 809). See RCA 0108.

## Options
1. Keep borrowing, add a P0-busy metric: the metric shows the problem but the drift goes on.
2. Turn borrowing off, measure P0-busy, alarm on long p0-standby (chosen).
3. Keep borrowing for red-PR fix runs only: still lets a worker leave the P0; the fix waits until the P0 ends.

## Choice
Option 2. `borrow_ok` in tools/route-cards-to-workers is always False: no borrowed card, no non-P0 fix run under a P0. The overflow rule of 0261 (spare assign-of-N card) stays. measure-worker-busy prints P0-busy % (minutes on P0 cards / worker minutes) next to busy, and the session facts show it. worker-alarm raises P0-STANDBY when a worker sits in p0-standby over 15 min, naming the cause (no P0 sub-cards, gsu queue, Verify, planner split). Related: dl-aa70087f (#4434, decision 0310).

## Why
An idle worker under P0 is a signal, not waste to hide. Measuring P0 attention and alarming on the gap points the work at the real fix: more startable P0 sub-cards.

## Undo
Revert the PR.
