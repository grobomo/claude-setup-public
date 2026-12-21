# 0157: a merge queue first needs an organization move
<!-- Index: 0157: merge queue needs an org move; replaces 0156's adopt-later steps (#1728) || accepted -->
Topics: board-and-github workers

Status: accepted, 2026-12-21 (manager, P0 #1728, in the Phase 5 acceptance post). Supersedes the "Why" reason "the change is reversible and can be made later in one manager step" and the "How to adopt it later" section of 0156. 0156's choice (no merge queue in Phase 5) stands.

## Context
0156 says the merge queue can be adopted later in one manager step: add `merge_group:` to the required workflows and turn on "Require merge queue" for `main`. Two older records on main say this repo cannot have a merge queue:
- 0125, option (a): on 2026-12-18, creating a ruleset with a `merge_queue` rule on this user-owned repo returned HTTP 422 "Invalid rule 'merge_queue'".
- 0127, option 3: merge queues need an organization-owned repo (GitHub docs link there). `gh repo view --json isInOrganization` still returns `false` (checked 2026-12-21).

0125, option (b), already rejected moving the repo to an organization: it changes the security boundary (owners, tokens, every remote and setting) for a throughput problem.

## Options
1. Keep 0156's adopt-later steps as written.
2. Replace them: a merge queue first needs the repo moved to an organization, which is the user's decision (a security-boundary change). The batch train (0125, #1455) stays the merge path.

## Choice
Option 2.

## Why
- Step 2 of 0156's list fails on this repo (0125's HTTP 422 test), so a manager who follows it later hits a dead end.
- An organization move changes owners, tokens and remotes. The global rules send security-boundary changes to the user.
- The batch train already gives the queue's main gain (test a group of PRs on top of main together, then merge them in order) without that move.

No new community check: the org-move choice was made in 0125; this record only corrects a step that cannot work.

## If the user wants a merge queue later
1. The user approves moving the repo to an organization (a new record, with the token and remote changes listed).
2. Then 0156's three steps apply: `merge_group:` in every required workflow, "Require merge queue" on `main`, and the merger hands PRs to the queue.
3. A new record supersedes this one and 0125's batch train.

## Sources
- wiki/decisions/0125-batch-merge-train.md, options (a) and (b).
- wiki/decisions/0127-refresh-cap-merge-on-disjoint.md, option 3 (GitHub docs link).
- wiki/decisions/0156-no-merge-queue-now.md, "Why" and "How to adopt it later".
- `gh repo view --json isInOrganization` -> `false` (2026-12-21).
