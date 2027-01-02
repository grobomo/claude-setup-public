# RCA: All workers idle 1 h+ while queued cards waited: the router dropped...
<!-- Index: RCA: All workers idle 1 h+ while queued cards waited: the router dropped... || #4981 -->

## Symptom
All workers idle 1 h+ while queued cards waited: the router dropped its cards list after 10 min of a GraphQL limit

## Timeline
2027-01-01 15:41 CST the router's board read starts failing (GitHub GraphQL limit) and every tick says "tick skipped: cards-json failed, cache N s old". 15:44 the user sees all workers idle (#4788). 16:12 the cache is 2551 s old, 0 worker processes at 16:21. Limit windows that day: 14:01, 15:07, 15:30-16:10. Source: card #4981.

## Cause chain (5 whys)
1. Workers idle: the router started nothing. 2. It skipped each tick: no cards list. 3. The last good list was refused once older than CARDS_CACHE_MAX_S = 600 s (#1586). 4. The 600 s cap was picked to stop a stale list starting moved or closed cards, and assumed a board outage lasts minutes; a GraphQL limit lasts up to 1 h. 5. Nothing re-checked a card on its own, so the only safe choice then was to drop the whole list.

## Why tests missed it
The #1586 test covered a 10 min cap, not an outage longer than it: no case had a limit window longer than the cap with a card waiting.

## Why nobody noticed sooner (missing alarm?)
worker-alarm ALL IDLE reads router data that a skipped tick does not refresh. Whether worker-alarm was also cut by the watchdog cap (dl-5c9342f6) is not verified here. Step 3 of #4981 (an all-idle alarm naming the skip reason) is the follow-up PR.

## Fix
tools/route-cards-to-workers: (a) while the gh-limit file blocked-graphql is in the future, a stale list stays usable until the block end + 300 s; a rate-limit error with no block file allows 3700 s; else 600 s as before. (b) on a stale list, start() asks REST (core counter) for the card: closed, held back or unreadable -> not started. Test: tests/test_router_stale_cards_limit.sh.

## Prevention
The test has 3 mutations (cap, re-check call, closed check) that it catches. Follow-up: the all-idle alarm, and a live check at the next limit: router-history rows with starts during the block.

## System that prevents it
Enforced by: tests/test_router_stale_cards_limit.sh; the all-idle alarm naming the skip reason: tests/test_worker_alarm_router_skip.sh (#5309)
Proof signal: router starts per GraphQL block window: more than 0 while worker-ok cards wait
Check: bash tests/test_worker_alarm_router_skip.sh
