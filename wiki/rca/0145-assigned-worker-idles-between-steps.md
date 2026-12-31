# RCA: an assigned worker idles 10 min between assign-steps (#4526)
<!-- Index: RCA: assigned worker idles between steps || fixed in #4526, part of #1728 -->

Found: 2026-12-31, planner draft dl-89543390 (part of #4294, from #3498). User ask (2026-12-29): "I need Claude 6 working on 1199 asap".

## Symptom
Numbers from the card's kept run: claude6 "assigned to #1199"; steps 38, 39, 40 ended 'done' after 4 to 7 min each (07:26-07:30, 07:51-07:58, 08:11-08:18); the gaps between them were 21, 13 min. Board: Verify 23, Now 1, Queued 1.

## 5 whys
1. The worker sat idle between steps. Why? assign_step waits until the tick log shows "assigned to #N" for ASSIGN_STEP_AFTER_MIN (10).
2. Why does the wait restart every time? assigned_min counts the unbroken run of "assigned" rows; a step run makes the ticks say "busy", which breaks the run, so after each step the count is 0 again.
3. Why was a wait added? To give the planner (the main supply of assign cards) a turn before the fallback step starts (#3580).
4. Why is that wasted? A planner draft takes 13 to 18 min, longer than the wait, and most runs posted nothing; a step that just ended 'done' made progress, so another is the best use of the worker.
5. Why did nothing catch it? Tests covered "starts after 11 min" and "held after stuck", never "next step after done"; no signal measured worker idle time between steps.

## Fix
After a 'done' end (within ASSIGN_STEP_CHAIN_MIN, default 60), the next tick starts the next step and logs "chain after done". A fresh assignment still waits ASSIGN_STEP_AFTER_MIN; 'stuck' and 'waiting' still hold ASSIGN_STEP_RETRY_MIN. Tests C1 to C5 in tests/test_route_assign_step.sh; mutation (drop the chain branch) fails C1.

## Research (rule 7)
Not done here: no Reddit access (asked via broker in the PR). Pattern: refill at a low watermark instead of a fixed timer (Linux workqueue docs, https://docs.kernel.org/core-api/workqueue.html, concurrency-managed pools wake a worker when none is running).
