# RCA: a takeover run that edited the PR was counted "ended without a PR" (#4665)
<!-- Index: RCA: takeover run counted as no PR || fixed in #4665, part of #1728 -->

Found: 2026-12-31, planner draft dl-3fd320db. Part of #1728.

## Symptom
Card #4643 (take over PR 4045 of card #4519) got "ended without a PR (failure 1 of 2)", then "failure 2 of 2", then the manager label, though both runs edited PR 4045.

## 5 whys
1. Why a failure? The run-end check found no open PR of that worker for that card (route-prs lists PRs by worker and card branch).
2. Why none? A takeover run works on a PR another worker opened, on a different card number: it opens no PR of its own.
3. Why did the "pushed to PR N" rescue (#1518) not apply? It needs the card text to say "push to PR N"; a takeover card names the PR in other words. It also counts commits only, and a takeover run may only edit the PR body or comment.
4. Why was nothing written for it? The fix-cap takeover (#4654) was built to make the job text complete, not to tell the router which PR the run is judged by.
5. Why no test? Every router test faked "a PR of this worker"; none ran a card whose PR belongs to someone else.

## Options
A: widen the "push to PR N" regex (fragile, still commits only). B: the router asks route-prs for all PRs mentioned in the card (too broad: any quoted PR would count). C: an explicit line `Takeover: PR N`, written by tools/delegate, and the router judges the run by that PR (chosen).

## Fix
- tools/delegate adds ` Takeover: PR N.` to a fix-cap takeover job text when absent.
- tools/route-cards-to-workers: takeover_pr(card) reads the line; with it, a commit on PR N, a body edit (lastEditedAt) or a comment that is not a router comment, after the run start, is success: note "W updated PR N (takeover)", card to review with that PR. No change: failure as today. No line: unchanged.
- Tests: tests/test_route_takeover_pr.sh (edit, comment, push, nothing, router-only comment, lookup failure, no line), tests/test_delegate_takeover_refusal.sh.
- Limit: a comment by anyone not starting with "[L4" counts, so an unrelated human comment during the run hides a no-op run once; the next run is judged again.
