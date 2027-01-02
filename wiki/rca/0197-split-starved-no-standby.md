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

## Options researched
Reddit could not be checked (blocked for my tools). Web and docs, counted by how often each idea recurs:
1. Reservation: hold the next free slot for the starved job, others fill around it. Slurm backfill (https://slurm.schedmd.com/sched_config.html), Oracle Grid Engine reservations (https://docs.oracle.com/cd/E19957-01/820-0698/eoqma/index.html), openQA holds a worker for starved parallel jobs (https://progress.opensuse.org/issues/40811). 3 independent sources.
2. Aging: raise priority the longer it waits (https://en.wikipedia.org/wiki/Aging_(scheduling), NERSC Slurm https://docs.nersc.gov/jobs/scheduling/). 2 sources.
3. Spare pool: keep N slots only for urgent work (Minion `--spare`, https://dev.to/kraih/high-priority-fast-lane-for-the-minion-job-queue-4711; JobRunr separate queues https://www.jobrunr.io/en/blog/prioritizing-background-jobs/). 2 sources; costs idle capacity.
4. Preempt a busy worker: no source recommends it for work this short; it would kill a paid run.

Pick: 1 (time-based aging gate of 30 min, then a reservation). Aging alone was the first fix and failed when every worker was busy: there was no slot to win. A spare pool idles a worker for hours when the planner is quiet. The reservation costs one card start, once, after 30 min of starvation. openQA notes the limit: busy workers cannot be reserved, only the next freed one.

## Fix
- After ROUTE_SPLIT_STARVE_S (1800 s) since the last split start (or the P0 start), `split_start` runs with no standby worker, on any free local worker, k at least 1. Cap, same-Plan backoff, load and STOP-ALL stay.
- Every worker busy or host-busy: it writes STATE/split-reserve (the P0 key). `assign` keeps the next free local worker (one only) out of a new card ("split-reserved"), the split runs on it and clears the file. A tick that returns before a start (same-Plan backoff, card cap) also clears it, so a held worker stays idle at most one tick (tests A10, A11).
- Alarm: no split for ROUTE_SPLIT_ALARM_S (7200 s) while new Plans were seen: one p0 item "P0 #N: split starved" with the minutes, Plan count, busy and standby counts, once per window (STATE/split-starve-alarm.json).
- Feed-dropped counts a post only when a split read it: done on main by #4790.
Pinned by tests/test_route_split_starved.sh (A1-A9).

## Prevention
- Follow-up: the split also reads older unsplit Plans, not only the newest.
- Follow-up card (step 5): re-offer keys feed-dropped since 2026-12-31 23:13 CST, see the PR comment for its number.

## System that prevents it
Enforced by: tests/test_route_split_starved.sh
Proof signal: hours without a split while the planner posts Plans: at most 0.5 plus one run length; a "split starved" p0 item count of 0.
Check: bash tests/test_route_split_starved.sh
