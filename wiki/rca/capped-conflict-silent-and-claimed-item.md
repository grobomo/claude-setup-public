# RCA: a capped conflicting PR claimed a manager item every tick and never re-alerted (#4767)
<!-- Index: RCA: capped conflict silent, sweep claims an item || fixed in #4767, part of #3950 -->

Found: 2027-01-01, planner draft dl-96c169b9, card #4767. Part of #3950.

## Symptom
PR 3603 got 296 sweep lines "fix cap hit and rebases used ... the manager has a secretary item (#547)" from 2026-12-29 03:19 to 2026-12-30 04:19 CST (numbers from the card's evidence, not re-read here: worker tokens cannot read the live log). Its five cap items were all closed by 10:11 on 2026-12-29; for 18 h after that no item existed, though the PR kept conflicting and got new heads. 1198 such lines over 29 PRs.

## 5 whys
1. Why no new alert? The router's cap branch (route-cards-to-workers fix()) notes only while `fixes.noted=0`.
2. Why did noted stay 1 on a new head? noted resets only in clear_noted(), on a clean flip (#1584). A PR that conflicts at every head never flips clean.
3. Why did the sweep say an item existed? Its line came from capped(), which reads `noted=1` only; it never looked for the item. (Main has since reworded it to "a planner card has it" (#4676), but it still never looked.)
4. Why did nothing catch it? Tests covered "new head, still red" (A3) only through a clean flip in between; no test had a new head that conflicts with no clean tick.
5. Why the gap? #1584 modelled "once per head" as "once until a clean flip", which is the same thing only when red and clean alternate.

## Fix (this PR)
- Router: while capped and conflicting, a head different from `cap_head` gets one new note and item (cap_head is then set to it). Same head: nothing. Tests A13-A16 in tests/test_route_fix_cap.sh.
- Sweep: cap_record() looks up the planner backlog entry `late-rebase-prN-*` or an open secretary item "PR N: fix cap hit" and names it, else says "no open item or planner entry found". Test: tests/test_merge_green_cap_record.sh.

Options not taken: resetting noted in the sweep (the sweep is read-only on routes.db by design); re-alerting every tick while no item is open (noise; the once-per-head bound is what #1584 wanted).
