# 0125: batch merge train replaces the serial train's one-at-a-time step (#1455)

<!-- Index: 0125: batch merge train replaces the serial step || merge queue unavailable, no org move, local squash with no-renames -->

Topics: workers testing

Status: accepted (manager decision; no new software, no boundary change). Supersedes the serial part of [0114](0114-serial-merge-train.md); the OK carry-over in 0114 stays.

## Context
On 2026-12-18 about 55 approved PRs waited to merge. The one refresh slot (#1357) updates one PR behind main at a time, so throughput is about one PR per CI cycle. Plan: [batch-merge-train](../plans/batch-merge-train.md) (measurements: card #1449).

## Options
- (a) GitHub's native merge queue. Test on 2026-12-18: creating a ruleset with a `merge_queue` rule on this user-owned repo returned HTTP 422 "Invalid rule 'merge_queue'". Not available.
- (b) Move the repo to an organization to get (a). Changes the security boundary (owners, tokens, every remote and setting) for a throughput problem. Rejected.
- (c) Keep the serial train. Too slow (above).
- (d) Our own batch train: build K approved PRs on main locally, run CI once on a draft PR, merge them in order under a token.

## Choice
(d). Spike results (phase 0b, 2026-12-18):
- CI on a batch: a draft PR from `batch/M12` runs all required workflows. A 2-PR batch was green in 140 s. The sweep already skips draft PRs.
- Squash tree: on 6 real PRs, the local `git merge-tree` tree equals GitHub's test-merge ref (`refs/pull/N/merge`) tree. The pushed batch tree equals the recorded tree T.
- Renames differ: a PR that renames a file an earlier batch PR edits merges clean locally (git's rename detection), but GitHub marks it conflicting (`mergeable: false`, `dirty`). Local `-X no-renames` gives the same modify/delete conflict as GitHub. So the batch build must use `-X no-renames`; a PR that then conflicts drops to the serial path.

## Why
- Keeps the #1281 rule: what merges is a tree that passed CI on the current main.
- No new dependency or boundary change ((a) is unavailable, (b) is a boundary change).
- Building conservatively (no renames) only drops a PR to the slow path; it never merges a tree GitHub would build differently. The per-PR tree check (T_i) in phase 2b stays as the backstop.

## Sources
- Command output, 2026-12-18: POST /repos/OWNER/REPO/rulesets with a merge_queue rule -> 422.
- https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue
- https://git-scm.com/docs/git-merge-tree and https://git-scm.com/docs/merge-strategies (ort, no-renames)
