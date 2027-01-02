# RCA: open cards never got a route label (#5002)
<!-- Index: RCA: open cards never relabelled || fixed in #5002, part of #1728 -->
Topics: board-and-github workers

Found: at 17:25 CST, 7 open delegate cards had no p0-of-1728 during P0 #1728; the router never started them (0 rows in router-decisions.jsonl for #4945, #4994, #4995). Nobody saw it for about 3 h.

## 5 whys
1. Why were they not started? The router holds a Queued card with no p0-of label while a P0 is open.
2. Why no label? Cards #4945 and #4948 were filed at 14:20, before the shared helper (tools/filer_route_label.py) merged at 14:34. #4960 is "part of #4945", which had none. #4980, #4981, #4994 are user keys (rule dl-e782dfc4, not built then).
3. Why did nothing add it later? Every fix (#4561, #4892, #4960) labelled a card at file time. None looked at cards already open (lesson 699: drive from the object).
4. Why no alarm? The board lint p0_label_gaps (#2310) only flags cards whose parent has a p0-of label. Direct parts of the P0 card have a parent with none.
5. Why did that stay hidden? No check compared "open cards the router holds" with "cards that should be routed"; the manager found it only by asking why workers were idle.

## Fix
- filer_route_label.sweep(): each clock tick (file-delegate-cards --clock) labels open, not Done, not manager, no worker-ok, no p0-of cards that are "(part of #P)" or a priority user key, through route-act adopt. Capped (10) and time-budgeted; one summary P0 log row per run.
- Lint p0_label_gaps also flags "(part of #P)" when P is the open P0 card.
- tests/test_route_label_sweep.sh: a fake board; the second sweep changes nothing. Mutant: drop the user-key rule, test fails.
Gap left: a chain (part of a card that is labelled in the same sweep) is labelled one tick later, not in the same tick.

## System that prevents it
Enforced by: tests/test_route_label_sweep.sh and the sweep in tools/filer_route_label.py (run by tools/file-delegate-cards --clock every 5 min)
Proof signal: open "(part of #P0)" or priority user key cards without p0-of-P0 after one sweep: 0
Check: bash tests/test_route_label_sweep.sh
