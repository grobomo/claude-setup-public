# RCA: P0 borrow only took worker-ok cards, so standby workers idled (#4283)
<!-- Index: RCA: P0 borrow needed worker-ok || #4283, part of #1728 -->
Topics: board-and-github

## Symptom
Heartbeat `claude5 p0-standby none-startable G 113 B 213`: 31 min in p0-standby, past the 8 min borrow wait (P0_BORROW_AFTER_MIN). Only 2 Queued cards had worker-ok (1199, 1238), both parents of open sub-cards, so not startable. Only 3 borrows since #3747 merged. The user: "is 1728 just having the same problem over and over with workers sitting idle?"

## Cause chain (5 whys)
1. Why idle? `borrow_card` in tools/route-cards-to-workers returned False for every pool card.
2. Why? It required the label worker-ok (#3747, decision 0261: "must carry worker-ok").
3. Why is that wrong? #830 dropped worker-ok for normal starts: tools/worker_card.py `held_back` says "No worker-ok needed (#830)". Few cards carry the label now.
4. Why was it added? 0261 gives no reason for it; it reads as a leftover of the pre-#830 rule.
5. Why did nothing catch it? Test O5 in tests/test_route_p0_overflow.sh asserted the wrong rule (a card without worker-ok is not borrowed), and no test counted borrowable cards on a real board copy. The refused borrow was also logged as G (P0 on, not a P0 card), so the idle cause hid it (lesson 1572).

## Fix
Decision 0291: a borrow uses the normal start rule (for_workers, not blocked, no open flag; this-host stays local via may()). A borrow refused past the wait gets its own why letter M.
