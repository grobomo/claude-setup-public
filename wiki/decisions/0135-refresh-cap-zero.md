# 0135: REFRESH_CAP default 0: disjoint PRs merge on green (#1583)
<!-- Index: 0135 REFRESH_CAP default 0: disjoint PRs merge on green (#1583) -->

Topics: workers
Status: accepted

## Context
Decision 0127 (#1523) let a green PR that is behind main merge without a refresh once it had been refreshed REFRESH_CAP (2) times and main's new commits share no file with it. In practice 48 approved PRs queued behind the one refresh slot (#1357); each took up to 2 update-branch + CI cycles, about 3 merges per hour. Backlog p95 was 2176 min over 63 PRs (#1420). The manager set REFRESH_CAP=0 in the live env on 2026-12-19; a fresh install still had 2.

## Options
1. Keep 2: safe but slow; the queue grows faster than it drains.
2. Default 0: a behind PR with no shared file merges at once; overlap or an unreadable compare still refreshes.
3. GitHub native merge queue: tests each PR on top of main, but needs branch protection changes and a new flow (a bigger change, own card).
4. Bigger batches (refresh several at once): more CI load, same per-PR cycles.

## Choice
Option 2: `env("REFRESH_CAP", "0")` in tools/route-merge-green-prs and tools/hand-merge-pr. The files_overlap() check stays.

## Why
Most PRs touch different files, so a refresh adds a CI run that cannot change the result of the merge's text. Risk left: two PRs with no shared file can still break each other (a semantic conflict). Merge queues exist to catch exactly that (Ramp, engineering.ramp.com/merge-queues); GitHub's "require branches to be up to date" is the strict form we drop here (docs.github.com, about protected branches). Safety net: CI runs on main after every merge, deploy-main rolls back, and #1560 auto-reverts a red main.

Rollback: set REFRESH_CAP=2 in the router env (no code change).
