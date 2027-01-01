# RCA: the approval-age watch could never be covered (#4773)
<!-- Index: RCA: approval-age unmeetable || fixed in #4773, part of #1728 -->

Found: 2026-12-31, planner draft dl-04f1d55e. Part of #1728, decision 0318.

## Symptom
Session facts 15:54 CST: "P0 support: none for approval-age (oldest card waits 218 h). Rule break: delegate it now". Three delegates landed (dl-1b3ce780 #4613, dl-3470b8e4 #4631, dl-8e40343f #4648) and the line came back each time. 9 of 10 Pending approval cards were user-only (bucket 2 or 4), 1 superseded (bucket 3).

## 5 whys
1. Why the rule break? approval() counted every card over 12 h.
2. Why never covered? Each delegate's card left the cover window (24 h, #4631) and the 12 h clock kept running.
3. Why did the clock keep running? Cards that only the user can run wait silently by rule (decision 0069: no pushes).
4. Why did the watch count them? It had no record of which cards are actionable; the #4648 sort was a wiki table written by hand.
5. Why did nothing catch it? No test put a user-only card past 12 h through the watch.

## Fix
- tools/sort-pending-approval writes $STATE_DIR/pending-approval-sort.json (card, bucket, reason, sorted_at) from the steps files; bucket 3 comes from wiki/queue/superseded.txt and is closed via `board drop`.
- approval() skips bucket 2 and 4 cards not edited since sorted_at and prints one info line instead (Grafana: no action possible -> dashboard, not alert).
- tests/test_sort_pending_approval.sh covers the five cases.

## Open
Nothing runs the sort on a timer yet: a follow-up card should schedule it (until then unsorted cards still count, which is the safe side).
