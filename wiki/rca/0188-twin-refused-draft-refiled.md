# RCA: a draft the board refused as a twin was filed again by a later split (#4764)
<!-- Index: RCA 0188: twin-refused draft filed again by a later split || #4764, part of #1728 -->

Found: 2026-12-30, planner draft dl-001b6ea2. Part of #1728.

## Symptom
The title "Set-up guide part 5: customer play without the builder roles" was refused as a twin of #4221 twice (two p0 items, 06:09Z and 06:21Z). A later split drafted the same title and it was filed as #4229; the manager dropped it as a twin.

## 5 whys
1. Why was it filed? The split loop sent the draft to tools/board add, and find_twin judged it fresh.
2. Why fresh? The refused rows live in STATE_DIR/twin-refused.json (router), which tools/board never reads.
3. Why did the router not use them? twin_save keeps rows only to re-file after a "not-twin" answer; no code read them on the next split.
4. Why did the first refusal not hold? The twin check compares against open cards at that moment; the card text and twin differed enough on a later run (a different tag, a changed open set).
5. Why no test? The tests covered one refusal and its p0 item, never a second split with the row kept.

## Fix
In split_make (tools/route-cards-to-workers), before tools/board add: a draft whose title (tag stripped, case folded) matches a kept twin-refused row whose twin is still open is refused again with that twin. No board call. When every refusal of a pass is of this kind, no new p0 item is queued: the row's own item is the open question. A closed twin lets the draft through. Test: tests/test_route_split_twin_again.sh.
