# 0119: batch merge train -- one CI run for up to 4 approved PRs (#1342)

Topics: workers

Status: accepted (manager decision; no new software, no boundary change). Supersedes the serial part of decision 0114; 0114's OK carry-over rule stays.

## Context
Decision 0114 merges one PR per CI run. Phase 0 of the batch plan (#1357, one refresh slot) merged on 2026-12-18. Measured that day: main took 47 commits in 12 h (about 3.6 merges/h, at most 8 in one hour), while about 40 approved PRs waited in hand trains and 64 PRs were open. That is roughly 11 h of queue, against the plan's stop bar of "under 30 min per PR". Two idle workers had no card to take because 42 cards were held by open PRs (router heartbeat, why H).

## Options
- (a) Keep the serial train (0114): safe, but the queue grows faster than it drains.
- (b) GitHub merge queue: organization repos only (0114, option a).
- (c) Batch train (plan wiki/plans/batch-merge-train.md): squash up to 4 approved PRs onto main locally, run CI once on that tree in a draft PR, then merge each PR in order and check main's tree after each.

## Choice
(c), built in the plan's phases 1-3.

## Why
- One CI run for k PRs: up to 4 times the merge rate with the same CI load.
- Keeps the #1281 rule: no tree lands on main unless CI passed on exactly that tree (the T_i check after each merge).
- Spike (phase 0b) results:
  - Triggers: a `batch/*` branch push plus a draft PR runs every required workflow. Push workflows (test-modules, check-wiki, scan-private-data) have no branch filter; local-tests and quickstart-ci need pull_request, which a draft PR gives. take-screenshots runs on pull_request. Read from .github/workflows/*.yml on 2026-12-18.
  - Squash trees: for the 15 latest merged PRs, `git merge --squash` of the PR head onto the squash commit's parent gave the same tree as GitHub's squash commit, 15 of 15. Seven of them were 1 to 8 commits behind main. A rename PR (859: 26 renames, 7 behind) also matched. git 2.52.
  - No "require up to date" policy on main: the only ruleset (protect-main) has deletion and non_fast_forward rules; classic branch protection is off (API 404).
- Community opinion (not official docs), from the plan: bors-style batching with bisect on failure is the usual answer when CI is the bottleneck.

## Sources
- https://bors.tech/essay/2017/02/02/pitch/
- https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue
- Command output, 2026-12-18: `gh api repos/PUBLIC_REPO/rulesets/ID`, `git log origin/main --since="12 hours ago"`, the squash-tree loop in the #1342 spike comment.
- Decision 0114.
