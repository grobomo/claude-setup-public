# 0114: serial merge train in our sweep; a manager OK carries over a pure branch update (#1287)
<!-- Index: 0114 Serial merge train; OK carries over a pure update (#1287) -->

Topics: workers

Status: accepted (manager decision; no new software, no boundary change)

## Context
"Require up to date" (#1281) is right: a PR's CI must have run on the current main. But with 4-6 approved PRs, each merge makes all others stale. On 2026-12-17 the hand-merge guard said "main moved" 5+ times in one evening (PRs 1013, 1015, 1016, 1018): every update costs a CI run (about 5 min) plus a new manager OK on the new head, and the sweep updated every behind PR at once, so all but one went stale again.

## Options
- (a) GitHub's native merge queue: only for organization-owned repos; ours is user-owned (docs below).
- (b) A third-party bot or Action (update-branch by lcdsmao, bulldozer, Mergify): new dependency with write access to the repo (rule 6), and none confirmed for user-owned repos.
- (c) Relax the guard: merge if main's new commits touch none of the PR's files. Cheap, but misses cross-file breaks (a renamed function, a test that now fails).
- (d) Our own serial train in route-merge-green-prs: update one PR at a time, merge it when its CI is green, then the next.

## Choice
(d), with one rule added: a manager OK (review "Manager: OK on SHA", or a pr-N-SHA.ok) also holds for a later head when that head only merges main into the reviewed one and the PR's own patch is unchanged (same `git patch-id` of merge-base..head). CI must still pass on the new head.

## Why
- Keeps the #1281 safety (CI on the current main) that (c) gives up.
- No new dependency, so no supply-chain risk ((b)); (a) is not available.
- One update at a time spends one CI run per PR instead of N per merge.
- The OK carry-over removes the human-shaped step (a fresh OK after every update) without trusting anything new: the reviewed diff is exactly what merges.
- Community opinion (Reddit, not official docs): a firsthand report of GitHub's merge queue silently reverting earlier PRs (April 2026), and a note that queues re-run CI per PR. Stack Overflow and Server Fault could not be reached (the search tool refuses those domains).

## Sources
- https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue
- https://reddit.com/r/github/comments/1stvrn7/github_merge_queue_issue/
- https://reddit.com/r/github/comments/1hdfode/is_anyone_aware_on_hot_merge_queues_are/
- https://awesome.ecosyste.ms/projects/github.com%2Flcdsmao%2Fupdate-branch
- https://github.com/wrslatz/bulldozer
