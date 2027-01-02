# RCA: router said "waiting for the auto reviewer" for 19 h on a reviewed, blocked PR
<!-- Index: RCA: review wait line named the wrong wait || #4887 -->
Found: 2027-01-01 09:28 CST, by the manager (delegate dl-23d3836e, #4834). Fix: card #4887.

## Symptom
Card #4665 (claude5) showed "waiting for the auto reviewer (PR 4170)" on every router pass for 19 h. The auto review was done: auto-reviews/pr-4170-29b2d46ff335.ok (manager-ok at head 29b2d46) existed, and merge-sweep logged "PR 4170: card #4665 blocked, skipped" (After: PR 4073, PR 4102, both open). Triage chased the reviewer instead of the blockers.

## Cause chain (5 whys)
1. Why the wrong text? tools/route-cards-to-workers, review state: any open PR with no fix or changes got the one fixed string.
2. Why one string? It was written (#312) when the only wait of a review row was the auto reviewer.
3. Why did that stop being true? Later features added other waits on the same row: the blocked label and After: holds (#445, #1336) and the .ok file (#1559) that means "reviewed, merge next".
4. Why not updated then? Those features touched the merge and unblock tools, not this status line; no test pinned what the line says per case.
5. Why did nothing catch it? Status wording has no check: the line is read by people and triage, not by code.

## Fix
The line now names the real wait (wording only, no change to which cards wait or merge): "card blocked after PR X, Y" when the card has the blocked label (refs from the unblock-cards After: cache, no network), "card blocked, waiting for unblock" when the cache has no refs, "reviewed, waiting for merge" when an auto review .ok exists at head, else the old text. tests/router/test_review_wait_text.py pins all four.

## System that prevents it
Enforced by: tests/router/test_review_wait_text.py
Proof signal: review rows with a .ok or blocked label shown as "waiting for the auto reviewer": 0
Check: python3 -I tests/router/test_review_wait_text.py

The test fails if any case falls back to the generic text (mutation shown in the PR). Lesson: wiki/lessons/4887-status-line-names-the-real-wait.md.
