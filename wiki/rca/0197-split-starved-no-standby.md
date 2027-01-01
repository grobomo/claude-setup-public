# RCA 0197: the #1728 split never ran without a p0-standby worker
<!-- Index: RCA 0197: split starved with no p0-standby worker (#4810) -->

Found: 2027-01-01 05:37 CST, by the manager, card #4810. Fix: this PR (starved split fallback in tools/route-cards-to-workers).

## Symptom
From 2026-12-31 23:13 CST (last split, claude4) to 2027-01-01 05:27 CST about 52 split passes logged "split #1728: no worker in p0-standby; wait". In that window the planner posted 23 Plans with 51 keys; none became cards. Keys posted twice came back as "feed-dropped KEY: posted 2x, no card" (items 10869, 10865; 10865 needed break-glass card #4809).

## Timeline
- 2026-12-19: the standby gate ships with #1568 (commit 8c95b0b37).
- 2026-12-31 23:13 CST: last split run.
- 2027-01-01 05:37 CST: noticed by the manager (6 h 24 min later).

## Cause chain
1. Why were Plans not filed? `split_start` returns when no worker is in p0-standby.
2. Why is a standby worker needed? The split was designed (#556) to feed idle workers: no idle worker, no need for new cards. It assumed the Plan would wait harmlessly.
3. Why did nothing run it after N minutes? There was no time-based fallback: the gate only looked at this tick's verdicts. P0 workers were busy or host-busy (load over 8 on 2 CPUs), claude6 was assigned to #1199.
4. Why were older Plans lost? The split reads only the newest Plan comment, so each new Plan hides the older unsplit one.
5. Why did feed-dropped fire? collect-planner-feeds counts a post as "posted" even when no split ran after it, so a key waiting for a split looks like a key the split refused.

## Why tests missed it
tests/test_route_split_count.sh (N3) pinned "no standby -> no split" as correct; no test covered time passing without a split.

## Why nobody noticed sooner (missing alarm?)
No alarm watches "planner posted but no split ran". The wait line is an ordinary log line every tick.

## Fix
After ROUTE_SPLIT_STARVE_S (default 1800 s) since the last split start (or since the P0 began), `split_start` runs the split with no standby worker, on any free local worker (the same pick as #1927), k at least 1. All other gates stay (cap, backoff on the same Plan, load, STOP-ALL). Pinned by tests/test_route_split_starved.sh.

Limit: when every worker is busy the fallback still finds no worker; steps 2-4 below cover that.

## Prevention
Follow-up cards (split of #4810):
- The split also reads older unsplit Plans, not only the newest.
- feed-dropped counts a post only if a split ran after it (modules/runner/collect-planner-feeds).
- Alarm: no split for 2 h while the planner posted -> watchdog item with the counts.
- After merge: re-offer keys feed-dropped since 2026-12-31 23:13 CST.

## System that prevents it
Enforced by: tests/test_route_split_starved.sh
Proof signal: hours without a split while the planner posts Plans: at most 0.5 (ROUTE_SPLIT_STARVE_S) when a local worker is free.
