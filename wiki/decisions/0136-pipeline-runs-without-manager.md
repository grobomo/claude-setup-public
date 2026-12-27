# 0136: The pipeline runs without the manager
<!-- Index: 0136 The pipeline runs without the manager || every stage automatic, one merger, auto-review approves outside tier S (#1420) -- proposed -->

Topics: workers
Status: accepted 2026-12-27 (manager, follows #3402: auto-approve is live, tools/review-worker-pr:371); was proposed (2026-12-19, P0 #1420)

## Context

On 2026-12-19 the user wrote on #1420: "NOTHING IN THE WORKER PIPELINE SHOULD BE YOUR JOB. NOT EVEN SUDO TICKETS" and "Build the system so that if I turn you off, nothing will stop or break". Measured the same day: 84 merges needed 156 hand-merge-pr and 167 approve-pr calls by the manager. When the manager slowed down (hours 15-16), workers fell to 0% busy. The batch train landed 0 of 69 batches, because serial and hand merges kept moving main underneath it. Details: [pipeline-rebuild-1420.md](../plans/pipeline-rebuild-1420.md).

## Options

1. Keep tuning the serial merge and manager review, as about 25 earlier P0 cards did. Measured result: about 5 merges/h, with the manager as a single point of failure.
2. Use GitHub's native merge queue. The docs read do not show that it is available for a repo owned by a personal account. Moving the repo to an organization is a security-boundary change.
3. Make every stage an owned automatic step: a card-writer agent, the router, workers, an auto-review that can approve outside tier S, and one merger as the only writer to main. The manager watches one flow line and fixes stages.

## Choice

Option 3. Tier S (decision 0133) is the only manager gate left, and only as an OK review: the merger merges tier S too. PRs that touch the review or merge path are never auto-approved. Sudo stays a user gate: workers write the steps, the manager reviews, the user approves the gsu run. hand-merge-pr is a break-glass tool that takes the merger lock first, behind a hook that needs a reason flag. The merge-path changes (lane A) land first, one at a time, by bootstrap hand-merge. Acceptance: with the manager switched off for 4 h, the flow line meets every target.

## Why

The manager was the bottleneck and a single point of failure. Gates fought each other: the serial merge moved main under the batch train. One writer to main ends that conflict by design, instead of by adding another gate. Practitioners' advice (Reddit, community opinion) is the same: use one merger and make the queue the only path to main.

## Consequences

- PRs outside tier S merge with no manager look before the merge. The manager audits afterwards, and `AUTO_APPROVE=0` rolls this back.
- Superseded parts of other decisions: the refresh slot (0127, 0135) and the capped split (0128) are retired once lane A step A2 and lane B step B1 land.
- PR heads in a live batch are frozen; standby rebases and branch updates skip them.
- The merger never stops itself; it skips a PR and alarms. merge-batch/STOP is for people only.
