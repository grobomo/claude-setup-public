# RCA: the sweep's CI-red send-back had no clear path for a body-only fix (#5208)
<!-- Index: RCA: CI-red send-back never cleared by a green body fix || fixed in #5208, part of #1728 -->

Topics: workers testing

Source: PR 3931 (#4364, claude3), head eb87c32; draft dl-588acadf.

## Symptom
The sweep sent PR 3931 back for lint=fail at 21:58Z. lint-live-check reads the PR body; the worker fixed the body at 21:59:42Z and the check passed on the edited event at 21:59:45Z. The PR was CLEAN, yet the sweep logged "sent back by manager, waiting for a fix push" every tick for about 9 minutes. Both fix runs were spent and a fix-cap alert was raised.

## Cause chain
1. sent_back() reads the route-prs "changes" flag. A "<!-- manager: changes -->" comment sets it until a push or a newer .ok.
2. No push came: a body edit is the right fix for a body-reading check.
3. The CI-red send-back (#3809) reuses that marker, whose clear rule fits a code ask, not a CI-state ask.
4. body_fixed() (#840) matches only auto-review asks, not "Merge sweep: CI red at commit SHA7".
5. Tests covered red -> push, never red -> body edit -> green at one head.

Why nothing caught it: lesson 840 (a send-back needs a clear path that matches its cause) was applied to auto-review asks only, not to the later send-back that copied the marker.

## Options
- A. The sweep's own CI-red ask counts as answered when the head is still SHA7 and the newest run of each named check is success. Chosen: the cause is the CI state, so the clear reads the CI state.
- B. Drop the marker from CI-red asks: loses the fix-run routing (#3809).
- C. Re-run on any body edit: clears asks that named code checks too.

Research (rule 7, official docs only; Reddit not reachable, so no community opinion):
- Mergify merge queue: a failed PR is dropped and the PRs behind it are tested again; a base-branch change makes in-flight tests stale and restarts them. Docs do not say whether a re-run alone re-queues. Source: https://docs.mergify.com/merge-queue/
- GitHub merge queue: a PR whose required checks fail is removed from the queue, the timeline shows why; the rest continue. Docs do not describe re-queue on a re-run. Source: https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue
- bors-ng: a failed batch is bisected and retried automatically; a single-PR batch is kicked back to its author. Source: https://github.com/bors-ng/bors-ng
- Takeaway: all three act on the current check state (fail -> remove, retry the rest), and none needs a new commit to re-test once the cause is gone. That matches our clear path keyed on the newest run per name (tools/ci_state.py).

## Fix
ci_red_cleared() in tools/route-merge-green-prs. Any doubt (no match, moved head, a named check missing or not success) keeps the old wait. A manual manager marker is unchanged. Test: tests/test_route_merge_green_prs_ci_red_cleared.sh.

Proof signal (from the draft): 7 days with no "waiting for a fix push" line on a PR whose head checks are all green.

## System that prevents it
Enforced by: tests/test_route_merge_green_prs_ci_red_cleared.sh
Proof signal: "waiting for a fix push" sweep lines on a PR whose head checks are all green, per week: 0
Check: bash tests/test_route_merge_green_prs_ci_red_cleared.sh
