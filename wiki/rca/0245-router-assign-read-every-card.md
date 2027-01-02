# RCA: router assign step grew from 30 s to 613 s and ticks were killed
<!-- Index: RCA: router assign step 30 s -> 613 s, ticks killed || #5253 -->
Found: 2027-01-02 01:11 CST, delegate dl-22a34b71 (card #5253, part of #1728). Fix: #5253.

## Symptom (numbers from the card)
- "timing: step assign": 6-34 s per hour until 2027-01-01 20:00, then 389 s (21:00), 485 s (22:00), 613 s (23:00).
- Whole ticks 638-822 s; ticks at 00:20:11 and 00:48:47 hit the 960 s kill ("step router: 960s rc 124", modules/claude/continuous-work/wake-idle-claude.sh).
- router-heartbeat.json stuck at 2027-01-01 23:33:46; measure-worker-busy showed 100+ min "no-data" per worker.
- Not load: "timing: step check" stayed 56-270 s in the same hours.

## Cause chain (5 whys)
1. Why was assign slow? `Router.boost_blockers` (#4927, commit 9a116ab5f, merged 20:49) called `blocker_prio.boosted(pool, self.card_text, stuck)`, and `card_text` runs tools/read-card (a gh call, about 1-1.5 s) for each pool card.
2. Why every card? `boosted` reads the text of each pool card above prio 1 whenever any P0 PR waits over 4 h, and the pool held about 400 Queued cards.
3. Why did it start at 21:00 and not at the merge? The reads start only once a P0 PR is stuck over 4 h; the pool then stayed stuck, so every tick paid about 400 reads.
4. Why was the cache no help? `card_text` caches only for one run (#3613); each tick is a new process.
5. Why did nothing catch it? The #4927 tests use 3 cards and a fake read-card that answers at once, so no test counts the reads or the time per card, and no alarm watches the assign step time (only the 960 s kill, which also kills the heartbeat write).

## Fix
`blocker_prio.cached_texts`: a disk cache STATE_DIR/blocker-texts.json of the PR numbers each card names, keyed by the card's board "updated" (project item) and "iu" (issue updatedAt, moves on a body or comment edit) from tools/board cards-json card_row, so a card is read again only after it changes; at most 20 new reads per tick (the rest on later ticks). Live cost: about 20 reads on the first tick, then only changed cards.

## System that prevents it
Also: a router tick over 600 s (ROUTE_SLOW_TICK_S) raises one idle_with_work pain (source rca.0245, one per hour); a tick killed by the 960 s timeout makes wake-idle-claude.sh run `route-cards-to-workers --tick-killed RC 960`, which gives the heartbeat a fresh time and a "tick: killed" error, logs a tick-killed row and raises the same pain.

Enforced by: tests/test_blocker_prio.sh (cache, real card_row shape) and tests/lib/route-parts/part-blocker-prio.sh BP4-BP13 (400-card board through Router.boost_blockers: cold at most 20 reads, warm 0, tick under 10x baseline; slow-tick pain; killed-tick heartbeat)
Proof signal: router log "timing: step assign": under 60 s on 5 ticks in a row
Check: bash tests/test_blocker_prio.sh
