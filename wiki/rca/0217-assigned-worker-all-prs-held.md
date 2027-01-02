# RCA: assigned worker with only held PRs starts nothing (#4874)
<!-- Index: RCA: assigned worker whose PRs are all held starts nothing || #4874, part of #1728 -->

## Symptom
On 2027-01-01 11:54 CST claude6 was idle 1209 min, 982 of them "assigned to #1199" (measure-worker-busy --causes). Its PR 4187 (#1199) was open 19 h with a changes review and 4 fix runs used; the OLD PR alarm named PR 4187, 4199 and 4245, all with this owner.

## Timeline
- Decision 0315 (2026-12-30): an assigned worker may start only its card or assign-of-N cards, even under a P0.
- PR 4187 used its fix runs and stayed sent back: the router had no fix left to start and the manager had no reason to look.
- The worker's tick row said "assigned to #1199" for 16 h. Nothing named PR 4187's hold.

## Cause chain (5 whys)
1. Why idle? The router found no startable card: may() refuses every card but N or assign-of-N.
2. Why was nothing of N startable? Its only PR was held (fix cap spent after being sent back), and a held PR starts no run.
3. Why did the row read "assigned" and not "waiting"? The idle branch prints the same text for "has work" and "all work is held".
4. Why no signal? ASSIGN-IDLE names worker and card, not why the card is stuck; the hold reasons live in route-prs and the fixes table, never joined.
5. Why did the design allow it? 0315 made ASSIGN a full lock with no rule for "the assigned card cannot move".

## Why tests missed it
test_route_assigned_red_pr_fix.sh covers a PR that needs a fix, not a PR that needs none because every fix is used.

## Why nobody noticed sooner (missing alarm?)
ASSIGN-IDLE fires after 10 min but carries no hold. The cause was in three places (ticks, PR reviews, fix counts).

## Options (rule 7)
Reddit: not asked (internal state). Decision 0314 ended borrowing because it hid P0 starvation. Here the worker is not free: its own card cannot move.
A: drop the ASSIGN entry when all held. Loses the assignment the user made (0315). Rejected.
B: allow any card. Re-opens borrowing. Rejected.
C: keep ASSIGN, name each hold in the router line, and while every open PR of N is held allow P0 cards only (chosen). It follows 0314 (P0 work, no drift to normal cards) and 0315 (ASSIGN stays the one list; DRIFT allows P0 cards).

## Fix
- pr_holds() in tools/route-cards-to-workers: one reason per open PR of the worker on N or assign-of-N: fix cap spent (a PR sent back with no push ends here), Reddit question open, approved and waiting for merge.
- The idle line and the tick row carry the holds ("holds: PR 4187: fix cap 2 of 2").
- may(): a worker whose open PRs on N are all held (at least one) may start a P0 card. The ASSIGN file is untouched, so the worker returns to N when a hold ends (it is not re-queued ahead of a running P0 card, a run is never preempted).
- Decision 0344.

## Prevention
Fixture test tests/test_route_assigned_all_held.sh: all PRs held -> holds named, worker gets a P0 card; one unheld PR -> no card; no PR -> assign-step as before.

## System that prevents it
Enforced by: tests/test_route_assigned_all_held.sh, tools/route-cards-to-workers
Proof signal: measure-worker-busy --causes, claude6 "assigned to #1199" under 60 min per 3 h
Check: bash tests/test_route_assigned_all_held.sh
