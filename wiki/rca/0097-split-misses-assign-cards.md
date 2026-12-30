# RCA 0097: the next split did not see the assign-of cards it filed (#4334)
<!-- Index: RCA 0097: split misses its assign-of cards || #4334, part of #1728 -->
Topics: workers

## Symptom
Split 1330 (claude4, 05:31) proposed 4 cards and made 0. Two were re-proposals of open cards #4253 and #4254, filed by split 1326 at 04:15 with the retired label pin-of-1199. Splits 1329 and 1327 also made 0 while claude4 and claude5 sat in p0-standby.

## Cause chain (5 whys)
1. The board refused two items as twins. Why: they were already open.
2. Why the split proposed them again: its prompt listed them nowhere. `split_prompt` in tools/route-start listed only open cards labeled p0-of-N under "In progress".
3. Why they lacked p0-of-N: an "(assign-of-M)" (formerly pin-of-M) item gets the labels assign-of-M and worker-ok, never p0-of-N (#3439, #3445, tools/route-cards-to-workers split filing).
4. Why tests missed it: the #3445 tests checked only the labels of one split run; none ran a second split prompt after a pin card was filed.
5. Why nobody saw the twin reasons: the second empty end for one Plan comment takes the "found nothing again" path, which printed one line with no reasons; only router-last.txt held it, and it is overwritten next tick.

## Why the system let it happen
The "in progress" list was keyed on one label while the filer used two label schemes. Nothing tied the list to what the filer writes.

## Fix
- `split_prompt` also lists open cards labeled assign-of-M or pin-of-M for each M tagged in this P0's Plan or planner draft.
- The found-nothing-again path writes the twin and overlap reasons to claude-work.log (the kept journal).
- Test: tests/test_route_split_lists_assign_cards.sh.
