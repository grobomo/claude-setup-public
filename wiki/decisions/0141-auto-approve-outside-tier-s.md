# 0141: The auto-review approves outside tier S
<!-- Index: 0141 Auto-approve outside tier S || the review writes the .ok for tier P and none; tier S and merge path wait (#1592) -->
Topics: workers
Status: accepted 2026-12-26 (#3402 backlog sweep: main implements it, tools/review-worker-pr:11); was proposed (card #1592, P0 #1420 step A3)

## Context

Every review verdict of the model still waited for the manager when the PR touched a tool whose name matched a regex in review-worker-pr (#1552 made tier P mergeable by the sweep).

## Choice

- The guard is tier S (tools/check-protected-paths exit 1) plus the review and merge path tools (review-worker-pr, approve-pr, self-merge-pr, hand-merge-pr, route-merge-green-prs, build-merge-batch, merge_*) and the review inputs: tools/grade-worker-pr, wiki/howto/review-worker-prs.md (the rubric) and modules/review-agent/ (plan A3: a PR must not be approved by the model it configures). Those get needs-main-review without a model call.
- Tier P (exit 4) and no tier are reviewed. no-blocking-findings writes the .ok (same file as tools/approve-pr). AUTO_APPROVE=0 turns the write off.
- Not in this PR (split): the automatic revert card when main goes red after a merge (decision 0133 follow-up, 0134 covers alarms only).
