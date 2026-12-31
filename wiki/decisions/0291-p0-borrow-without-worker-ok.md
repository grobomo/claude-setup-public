# 0291: P0 borrow needs no worker-ok (#4283)
<!-- Index: 0291 P0 borrow without worker-ok || accepted, supersedes the worker-ok part of 0261, part of #1728 -->
Topics: board-and-github

Superseded by 0314 (#4453): P0 borrowing is off; this record is history.

## Context
Decision 0261 (#3747) let a p0-standby worker borrow only a card with worker-ok. #830 had already dropped that label for normal starts. Result: workers idled 30+ min (RCA 0089).

## Options
1. Keep worker-ok, add it to more cards: manual, drifts from #830.
2. Borrow follows the normal start rule (`for_workers`, not blocked, no open flag; may() keeps this-host local and the other start checks).
3. Prefer worker-ok cards first, then others: more code, no evidence worker-ok cards are safer now.

## Choice
Option 2. Supersedes only the "must carry worker-ok" part of 0261; the start order (P0, overflow, borrow) stays. A borrow refused after the wait (open flag) is logged with why letter M, not G (lesson 1572).

## Why
One start rule for all starts (#870: one rule so router and route-start cannot drift). Option 3 was left out: simplest correct design; pool order already decides.
