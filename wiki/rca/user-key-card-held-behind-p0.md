# RCA: a user key's card was held behind the P0 (#4960)
<!-- Index: RCA: user key card held behind the P0 || fixed in #4960, part of #4945 -->

Found: user key carded as #4946 with labels bug, by-claude, prio 3. The router started two p0-of-1728 cards and skipped it while 38 Queued p0-of-1728 cards were unowned. The manager added p0-of-1728 and P1 by hand ten minutes later.

## 5 whys
1. Why was the card skipped? The router holds back a Queued card with no p0-of label while a P0 is open (tools/board, p0-of check).
2. Why had it no p0-of label? tools/file-delegate-cards gave p0-of-N only to "(part of #N)" cards (#4892); a user key has no part-of line.
3. Why did the filer not treat a user key specially? The user band (#4945) only changed order and the cap, not the labels.
4. Why did nothing flag a user card held 10+ min? No check compares a user-key card's labels with the router's hold rule.
5. Why no test? The tests covered the part-of path only, never a priority user row.

## Fix
A user row passes --label P1 plus p0-of-N (N from the router's P0 file, the same source as #4892) while a P0 is open. P1 is not P0, so a real P0 card still comes first. See decision record 0348.
Mutant: drop the p0-of label; tests/test_filer_route_label.sh fails.
Gap left: no alarm for a held user card (why 4); file a card if it recurs.
