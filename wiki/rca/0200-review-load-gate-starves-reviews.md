# RCA: the load gate deferred reviews with no maximum wait (#4820)
<!-- Index: RCA: load gate starves the auto reviewer || fixed in #4820, part of #1728 -->

Found: 2026-12-31, planner draft dl-845a0f5c. Part of #1728.

## Symptom
10 open worker PRs waited "for the auto reviewer"; 3451 "local busy: load high" skips in claude-work.log; load 8-11 on 2 CPUs against the gate ROUTE_MAX_LOAD = 4 x CPUs = 8.

## 5 whys
1. Why did PRs wait hours? Router.review returned "auto-review not now" on every tick.
2. Why? limits_or_local_busy (host_busy) said load high; the same gate also stops new workers.
3. Why did load stay high? Workers and the router itself cause the load; a review never got to add less.
4. Why no end? The gate had no maximum age: a deferral was stateless, so it could repeat forever.
5. Why no alarm? Skips were only log lines; nothing counted or aged them.

## Options (rule 7 not run here: no Reddit access; cited as unchecked)
- A. Max deferral age, then one review runs anyway, one at a time (chosen: smallest, testable, no new host).
- B. A review lane on another VPS: larger, needs deploy; later.
- C. Exclude the review agent's own children from the load: load is not split by parent in /proc/loadavg; fragile.

## Fix
route-cards-to-workers: review_load_gate stores the first deferral per PR head; past ROUTE_REVIEW_MAX_DEFER (1800 s) one review runs, a pending review blocks a second, low memory is never overridden, and a pain (idle_with_work) is raised once per head. Tests V30-V32 in tests/lib/route-parts/part2.sh; mutation (cap check forced true) is caught by V31.

## System that prevents it
Enforced by: tests/lib/route-parts/part2.sh (V30-V32) and the pain signal review-deferred
Proof signal: reviews deferred past 30 min per day: 0
Check: manual no command measures this signal yet, a person reads it
