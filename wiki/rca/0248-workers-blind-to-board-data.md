# RCA: workers cannot read board data, so tests stall (#4934)
<!-- Index: RCA: workers blind to board data || fixed in #4934, part of #1728 -->
Topics: board-and-github workers

Found: 5 worker PRs (3832, 4073, 4248, 4249, and the flags on #4688, #4697) stalled because a test needed real board rows and the worker token gets 404 on the board repo. The manager hand-posted 24 twin rows and 177 delegate rows as a stopgap. (The earlier draft 0185 number was taken by another RCA; this is its replacement.)

## 5 whys
1. Why did the PRs stall? The tests needed real rows; workers had only invented ones.
2. Why no real rows? The worker token cannot read the board repo (a security boundary, correct).
3. Why did nobody give them a safe copy? Each time the manager scrubbed a dump by hand, so the need looked one-off.
4. Why did it repeat 5 times? No standing path existed from board state to a place a worker clone can read.
5. Why did nothing flag it? A stall looks like a slow PR, not a missing data feed.

## Options (research)
- (a) Scheduled export of a scrubbed, sha-stamped snapshot to a branch workers can fetch. CHOSEN: no new privilege, runs on the manager host, reuses the wiki deny-list scanner.
- (b) A manager-host replay runner triggered by a label: more moving parts, and the label path is for the router only (#1246). Not built.
- (c) A read-only board token for workers: a security-boundary change. Proposed decision only, not applied: it would let any worker read private cards.
- Reddit: asked via broker (see PR body). Community opinion is not yet in.

## Fix
- tools/board-snapshot export: copies delegate state logs, drops (never redacts) each row the private-data scanner flags, writes MANIFEST with sha256 and counts. --publish force-pushes to branch board-snapshot.
- tools/board-snapshot fetch: a worker clone fetches that branch, unpacks, verifies every sha256.
- tests/test_board_snapshot.sh: export, publish, fetch round trip, a dropped flagged row, a tamper check. Mutant: skip the scan, test fails.
Gap left: twin rows and board cards are not in FILES yet (their state file names were not readable from a worker host); add names to FILES in tools/board-snapshot. The timer is a manager step (PR body).

## System that prevents it
Enforced by: tests/test_board_snapshot.sh and tools/board-snapshot
Proof signal: a worker clone runs `tools/board-snapshot fetch DIR` and gets a MANIFEST with rows > 0; count of cards flagged "needs a pasted dump": 0
Check: bash tests/test_board_snapshot.sh
