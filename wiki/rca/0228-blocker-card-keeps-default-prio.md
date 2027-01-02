# RCA: a card that blocks P0 PRs kept prio 3 (#4927)
<!-- Index: RCA: blocker card keeps default prio || fixed in #4927, part of #1728 -->
Topics: board-and-github workers

Found: 2027-01-01, planner draft dl-d8499165. Card #4789 (auto-review pending-CI fix) was 25th of the P0 cards in Queued at prio 3. Its Done-when named PRs 4022, 4105, 4071 and 4123, and P0 PR 4073 (#4527) had waited 19 h for an OK. The manager set P1 by hand.

## 5 whys
1. Why did #4789 wait? The router sorts the Queued pool by (prio, pin, number) and #4789 had the default prio 3, so 24 cards went first.
2. Why prio 3? The filer sets prio from the card's own urgency; nothing reads what the card unblocks.
3. Why did nothing read that? Card text is not in cards-json, and the sort is a pure number sort. Only the manager's eye joined "card names PR" with "PR waits".
4. Why no signal? Age of an open PR was watched (stale-PR alarms) but never turned into a rank for the card that fixes it. The pain scorer (#3646) scores signals into pain records; it never sets a card's prio, so it does not cover this.
5. Why no test? Each piece was tested alone (sort, PR list); the join was nobody's job.

## Fix
tools/blocker_prio.py plus Router.boost_blockers: when a Queued card's text names (as "PR N" or "PRs N, M and K") an open PR of a P0 card (prio 0 or label p0-of-N) that is older than 4 h, the router ranks that card as prio 1 for the tick. The board keeps its prio. No open-PR list, or no stuck PR: no card text is read and nothing changes. The log line is "#N boosted to P1: names P0 PR ...". Tests: tests/test_blocker_prio.sh, and the BP cases in tests/lib/route-parts/part-blocker-prio.sh (fail on main: no boost).

## System that prevents it
Enforced by: tests/test_blocker_prio.sh and tests/lib/route-parts/part-blocker-prio.sh (BP1 to BP3)
Proof signal: Queued cards naming a P0 PR older than 4 h that the router did not log as "boosted to P1", 24 h after merge: 0
Check: bash tests/test_blocker_prio.sh
