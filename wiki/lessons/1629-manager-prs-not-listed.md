# Lesson: a review list built from worker branches never shows the manager's own PRs (#1629)
Topics: workers board-and-github
<!-- Index: Lesson: manager PRs were not in the review list (#1629) -->

PR 1384 (an RCA, wiki only, CI green) sat 1 h unreviewed. Cause: every router path that finds PRs (`route-prs`, `route-prs --open`, the orphan review, the heartbeat "review" list) keys on a worker branch `claudeN/CARD-*`. The manager's branch has no card, so no route row, no review and no Stop hook prompt existed for it.

- The manager has no self-review (one GitHub login, no formal approve), so the fix lists the PR instead: `route-prs --manager` and the router step `manager_prs` add finished, unapproved manager PRs to the heartbeat `review` list as `manager: URL`.
- When a feature is defined by a branch-name pattern, ask who is outside the pattern and whether anyone looks at them.
- Test with a fixture PR whose branch is not a worker branch (tests/test_route_prs_manager.sh, M1-M4 in tests/test_route_orphan_review.sh).
