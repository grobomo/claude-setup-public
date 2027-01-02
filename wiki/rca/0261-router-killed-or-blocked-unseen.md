# RCA: router ticks killed or blocked for hours with no alarm
<!-- Index: RCA: router ticks killed or blocked for hours, no alarm || #5379, follows RCA 0245 (#5253) -->
Found: 2027-01-02 05:43 CST, delegate dl-60d0ff06 (card #5379, part of #1728). Fix: #5379.

## Symptom (numbers from the card, 6 h of journal)
- 0 "timing: tick" lines (no tick finished), 11 "router failed (rc 124)" kills, 23 runs that exited "another route run is active".
- router-heartbeat.json last written 03:48. No alarm fired; the manager found it by hand.

## Who holds the lock (card step 1)
Two callers take routes.db.lock (non-blocking flock, closed when the holder dies, so a killed holder never keeps it): the wake tick (timeout 960 s) and the route-now pass (`claude-route-now --pass`, timeout 145 s). So the lock is held at most 145 s by route-now and up to 960 s by a wake tick. The comment "a cut pass is redone by the next wake run" was true only when the wake tick got the lock: the wake tick did not wait, so every time a route-now pass (about every minute while a run has ended) held it, the wake tick exited "another route run is active" and lost its whole pass. I could not read the live journal from a worker clone, so the 23 exits are explained from the code, not proved by log times; the new lock note (below) makes the holder visible next time.
Also: while assign took 600 s+ (RCA 0245) every wake tick was killed at 960 s and every route-now pass was cut at 145 s, so no pass ever finished and no code path wrote the heartbeat.

## Fix (card steps 2-4)
- Step 2, choice: the wake tick waits for the lock (ROUTE_TICK_LOCK_WAIT, 170 s from wake-idle-claude.sh = route-now cap 145 s + 10 s kill + margin) instead of exiting. Why this and not a priority scheme: route-now is already time limited, so the wait is bounded; no new lock, no preemption, the old "exit at once" stays for every other caller.
- The holder writes "ROLE pid P since TIME" into the lock file (ROUTE_HOLDER: wake, route-now); losers open it with "a+" so they no longer wipe it.
- Step 3: 3 kills (`--tick-killed`) or 3 lock exits in a row (STATE/router-streak.json, ROUTE_STREAK_N) give ONE manager item (secretary alert) naming the holder; any finished tick resets the streak. The 600 s slow-tick pain is from #5253.
- Step 4: #5253 already writes the "tick: killed" heartbeat error and a tick-killed row (this is the existing code the card asked to reuse); measure-worker-busy --causes now shows that row as "router killed" instead of "no-data".

## Why nothing caught it
1. The only alarms read the heartbeat, which a killed tick never writes; the #5253 mark came after this outage.
2. A lock exit returns 0 with one line, so "23 in a row" looked like normal quiet.
3. No test ran a wake tick against a held lock.

## System that prevents it
Enforced by: tests/lib/route-parts/part-blocker-prio.sh BP14-BP21, tests/test_wake_idle_claude.sh, tests/test_measure_worker_busy.sh
Proof signal: router-heartbeat.json never older than 20 min over 2 h; no manager item "Router ticks ... in a row"
Check: ROUTE_TEST_ONLY=blocker bash tests/test_route_cards_to_workers.sh
