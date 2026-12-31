# RCA: borrowing let workers drift off the P0 (#4453)
<!-- Index: RCA: P0 borrow drift || #4453, part of #1728 -->
Topics: board-and-github

## Symptom
Workers sat in p0-standby/none-startable for hours while the P0 had no startable cards (c2 239 min, c3 492, c4 674, c5 809), yet the fleet looked busy because they ran normal cards. The user: "If there's no P0 cards available that's a problem we need to fix, not let workers drift off the P0."

## Cause chain (5 whys)
1. Why did workers leave the P0? The router let a p0-standby worker borrow a normal card after 8 min (decisions 0254, 0265, 0291).
2. Why was that built? Idle workers looked like waste (user R21, #3655), and the fix was to give them work.
3. Why did nobody see P0 starving? measure-worker-busy counted borrowed work as busy; no number showed time on P0 cards.
4. Why was it accepted? The manager accepted 0254 on the busy number alone.
5. Why no alarm? worker-alarm had LOW-BUSY only; p0-standby was treated as "on purpose".

## Why the system allowed it
The one metric (busy %) rewarded any work. Nothing measured P0 attention or named an empty P0 supply.

## Prevention
Decision 0314: borrowing off; P0-busy metric; P0-STANDBY alarm; tests that fail if borrowing returns (tests/test_route_p0_borrow.sh, test_route_p0_borrow_fix.sh, test_worker_alarm_p0_standby.sh).
