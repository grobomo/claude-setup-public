# 0246: the planner keeps at least all workers + 2 startable cards, and may post every 5 min
<!-- Index: 0246 Planner floor: max(workers + 2, standby + spare), 5-min window (#3526) -->
Topics: workers

Status: accepted, 2026-12-27 (card #3526, planner draft dl-ccd25559, part of #1728). Supersedes the planning trigger of 0241 (and the 0041-era rule "standby + spare - supply") and the sizing rule in wiki/plans/auto-p0-cards.md step 4 ("as many items as workers wait for: standby + spare - supply"). The spare value (5) and the item cap (10) of 0241 stand.

## Context
The planner only counted p0-standby workers. When every worker was busy, standby was 0, so the floor was just SPLIT_SPARE (5): with 5 or more workers, the queue could hold fewer cards than workers, and each merge left a worker with nothing to start. The 15-min post window also let the queue drain between runs.

## Options
1. Keep standby + spare, 15 min.
2. Floor max(all workers + 2, standby + spare), window 5 min.
3. Floor all workers + spare (bigger drafts, more stale cards).

## Choice
Option 2. Not starved when startable p0-of-1728 cards >= max(all workers in the router heartbeat + 2, p0-standby workers + SPLIT_SPARE). need_items asks for floor - supply (1..10). WINDOW_S = 300.

## Why
Every worker then has a next card plus two to spare, even when none is on standby; the standby rule still applies when it is higher. A 5-min window refills the queue faster; the planner still runs only when starved, so cost grows only when cards are short. Tests: tests/runner/test_planner_run.py (5 busy workers: 6 cards starved, 7 not; need_items(0, 3, 5) = 4; WINDOW_S 300).
