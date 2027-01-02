# RCA: #4883 deadlocked behind PRs that wait for the review it automates (#5063)
<!-- Index: RCA: After gate vs needs-main-review PRs || fixed in #5063, extends RCA 0227 -->
Topics: workers board-and-github

Part of #1728, #4843. Extends [RCA 0227](0227-overlap-gate-cycle-block.md); see decision 0346.

## Symptom
- #4883 (wire tools/review-self-change-pr into the merge path) held "After: PR 4073, 4102, 4170, 4255, 4268, 4288". PRs 4255 and 4268 sat at needs-main-review, the state #4883 exists to clear. Self-change PRs waited 9-19 h for a hand review (from the card text, not re-read live).

## 5 whys
1. Why blocked? after_pass/unblock hold a card until every After: PR is merged or closed.
2. Why did two PRs not merge? A needs-main-review PR moves only by hand review, and #4883 is what removes that step.
3. Why did decision 0346 not see it? It finds only cycles written in a PR body ("After: #N"); neither PR names #4883.
4. Why no rule? Lesson 3769 says a PR the router holds cannot conflict soon, but only for red PRs in the overlap check.
5. Why did nothing alert? The stall note (#5040) fires after 2 h but does not lift.

## Gates listed
- tools/unblock-cards: after_pass (Queued cards), unblock (blocked cards), lift_after (file overlap). The first two call cycle_prs, the one place fixed here.
- tools/route-cards-to-workers runs unblock-cards each tick and only reads its lines; it has no own After: gate. Its red-PR hold (#3769) is a separate overlap check.

## Prevention
cycle_prs also ignores a PR whose saved auto-review at its current head says needs-main-review (decision 0356). Proof: tests/test_after_gate_review_verdict.sh.

## System that prevents it
Enforced by: tests/test_after_gate_review_verdict.sh (R1 fails if a needs-main-review After: PR holds a card again)
Proof signal: cards held on a needs-main-review After: PR for over 2 h: 0
Check: bash tests/test_after_gate_review_verdict.sh
