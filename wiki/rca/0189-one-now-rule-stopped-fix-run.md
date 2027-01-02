# RCA: the one-Now rule moved a routed card out of Now and the router stopped its fix run (#4762)
<!-- Index: RCA: one-Now rule stopped a fix run || fixed in #4762, part of #1728 -->

Found: 2027-01-01, planner draft dl-3d0c7c09. Part of #1728. See also #4162.

## Symptom
From the card's evidence (router log, board events), not re-run live:
- claude2 held two routes: #4251 running and #4247 review (PR 3816 open).
- #4247 changed column at 2026-12-30T11:35:34Z (project_v2_item_status_changed) with PR 3816 still open.
- The router then started a fix run on #4247 ("fix run 4 of 2"); 10 minutes later it logged "card closed, moved or unlabelled -> stop, free" and released the route. PR 3816 stayed at head bb4723a: the run pushed nothing.
- Two minutes later "orphan PR 3816 -> review (#4247, no route)" re-made the route, and a manager alert "conflict, no route" had already been filed.

## 5 whys
1. Why was the fix run stopped? tools/route-cards-to-workers counts a running route whose card is not in Now for two ticks after GRACE_S (600 s) as "moved" and stops it. #4247 was in Queued.
2. Why was it in Queued? `board focus`/`sync-now` move every Now card not in the wanted set to Queued once its task line has been gone NOW_GRACE_MIN (30) minutes (grace_held in tools/board). A review route has no task line while its worker runs another card, so #4247 left Now.
3. Why did the fix-run start not put it back? The start's `now 4247 claude2` left no column event after 11:35:34Z (card evidence). Whatever the cause of that one call, nothing later re-asserted Now: the running-route branch only refreshed the status line.
4. Why did the one-Now rule ignore the route? It reads only task lines and (since #1424) running routes.db rows; review rows were left out on purpose (#1424c: they are not pulled into Now), but nothing said they must not be pushed out either.
5. Why did no test catch it? The Now tests covered one card per worker; none had a worker with a running card and a review card past the grace.

## Fix (#4762)
- tools/board: routed_cards() reads every routes.db row; grace_held keeps those cards in Now (they are never pulled in, only not pushed out). ASSIGNMENT_SOURCE=tasklines (the #1424 rollback) turns it off.
- tools/route-cards-to-workers: a running fix run (row has a PR, card OPEN) whose card is not in Now is kept and the card is put back with `act now`, instead of being stopped. A plain run moved out of Now is still stopped (D5: the manager's way to stop a run).
- Tests: tests/test_board.sh 4762a/4762b, tests/test_route_cards_to_workers.sh D6.

## Why the system let it happen
Two rules owned the same column with different inputs: the board read task lines, the router read routes.db. Each was right alone; together they fought. The long-term fix is one source (routes.db) for "is this card active", which #1424 started.
