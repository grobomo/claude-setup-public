# 0156: no GitHub merge queue now
<!-- Index: 0156: no GitHub merge queue now (#1802) || accepted -->
Topics: board-and-github workers

Status: accepted, 2026-12-21 (card #1802, step 12 of wiki/plans/rebuild-phase-5.md). Part of #1728. Closes the master plan's section 16 check "does GitHub's merge queue work for this repo" as "not needed now".

## Context
GitHub's merge queue tests each PR on top of the PRs queued before it, then merges in order. To use it, every required workflow must also run on the `merge_group` event, and a branch-protection rule (or ruleset) must turn on "Require merge queue" for the target branch; the docs say the rule cannot use a wildcard branch name (GitHub docs, Sources).

Two facts from this repo:
- Adding `merge_group` means editing files under `.github/workflows/`. Worker tokens lack the `workflow` scope and cannot push those files (wiki/worker-notes.md, #438, #453). So only the manager could make the change.
- The master plan measured a median of 43 min from PR open to merge (wiki/plans/rebuild-phase-5.md, "Merge queue"). Most of that is CI and review; merging is not the bottleneck.

## Options
1. Adopt the merge queue now: workflow patch plus branch protection, done by the manager; the merger hands PRs to the queue.
2. Do not adopt it now; the merger (`route-merge-green-prs`, the self-merge-pr gates) stays plain code. Revisit if merging becomes the bottleneck.

## Choice
Option 2: no merge queue in Phase 5.

## Why
- It fixes a problem we do not have: queue time is small next to CI and review time.
- It needs a workflow edit and a branch-protection change, both manager-only, during the Phase 5 cut-overs that already carry the most live risk.
- It would add a second merge path beside the merger while the review and merge pair is being moved, which makes the shadow compare harder to read.
- Cost of waiting is low: the change is reversible and can be made later in one manager step.

## How to adopt it later
If the user wants it (for example, many PRs go stale against main, or "conflict" fix runs grow), the manager does it as one step, put under `## Needs the manager` in a PR body (wiki/worker-notes.md, #911):
1. Add `merge_group:` to the `on:` block of every workflow whose check is required.
2. In branch protection for `main` (exact name, no wildcard), turn on "Require merge queue".
3. Change the merger to add PRs to the queue instead of merging them, with its tests, in a normal worker PR.
Write a new decision record that supersedes this one.

## Sources
- GitHub docs, managing a merge queue: https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue
- wiki/plans/rebuild-phase-5.md, Pair 2 "Merge queue" paragraph and step 12.
- wiki/worker-notes.md, "push refused for .github/workflows" (#438, #453) and "Needs the manager" (#911).
