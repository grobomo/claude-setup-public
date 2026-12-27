# 0127: Refresh slot: after 2 refreshes, merge when main's new commits share no file
<!-- Index: 0127 Refresh slot: after 2 refreshes, merge when main moved only in other files (#1523) -->

Topics: workers testing
Status: superseded by 0136 2026-12-27 (manager, follows #3402: the refresh cap now defaults to 0, so the slot is retired, tools/hand-merge-pr:541); was proposed (2026-12-19, card #1523)

## Context

The merge sweep refreshes a green PR that is behind main (`gh pr update-branch`, #1281) and lets only one PR refresh at a time (#1357). When main moves during every CI run of the slot holder, the holder is refreshed forever and every other behind PR waits behind it (#1523: PR 1224 held the slot; MERGE BACKLOG p95 about 1220 min). main has no GitHub branch protection, so "up to date before merge" is our own rule.

## Options

1. Merge when the new main commits share no file with the PR; else refresh.
2. After a "main moved" refresh, release the slot (holder to the back).
3. GitHub merge queue.
4. Cap refreshes per holder, then merge on green.

## Choice

Options 1 + 4 combined: the first 2 refreshes (REFRESH_CAP) work as before. From then on a green holder that is behind merges if the files main changed since the PR's base and the files the PR changed do not overlap (GitHub compare API, both directions). Overlap or unreadable: refresh again.

## Why

- Option 1 alone drops #1281's protection on its first try: PR 999 and PR 1011 shared no file and still made main red together. Keeping 2 refreshes keeps that protection in the normal case; the cap only opens when main is clearly moving faster than CI.
- Option 2 only moves the livelock to the next PR: any holder meets the same moving main.
- Option 3 is not available: merge queues need an organization-owned repo (https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/merging-a-pull-request-with-a-merge-queue); this repo is user-owned (`gh repo view --json isInOrganization` -> false).
- Option 4 alone merges file-overlapping PRs untested; the overlap check keeps those refreshing.

Residual risk: a semantic clash in different files after 2 refreshes reaches main; main's CI and the deploy check catch it, as for any merge. Community opinion (Reddit) asked via the router broker.
