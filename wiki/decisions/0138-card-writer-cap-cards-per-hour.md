# 0138: the P0 card writer targets free + 2 and caps cards per hour
<!-- Index: 0138 P0 card writer: free + 2, cards per hour cap (#1593) -->
Topics: workers

Status: accepted, 2026-12-19 (card #1593, step B1 of plan pipeline-rebuild-1420, P0 #1420). Supersedes 0128 (the split run cap).

## Context
The auto-split (#556) ran only when a worker already sat idle in p0-standby, wrote at most one card per idle worker, and was capped at 3 runs per 2 h (0128). So a worker that freed up found no card waiting, and the manager kept writing P0 cards by hand (#1420: card writing is not the manager's job). Cards it wrote could also touch files an open PR changes, which made merge conflicts later.

## Options
1. Keep 0128 and let the manager top up.
2. A new timer and agent next to the router.
3. Keep the router's split run (it already runs every router tick, read-only, and writes cards with tools/board add) and change its trigger, cap and checks.

## Choice
Option 3, in tools/route-cards-to-workers:
- Trigger: startable p0-of-N cards < p0-standby workers + 2 (`SPLIT_SPARE`); a run proposes up to that gap.
- Cap: `ROUTE_CARD_CAP` cards per rolling hour (default 6, 0 = off), counted from the cards each run wrote (new `splits.made` column). It replaces `SPLIT_MAX` and `ROUTE_SPLIT_WINDOW`.
- Overlap: a proposed card whose Plan names a file an open PR changes is skipped (`ROUTE_PR_FILES_CMD`, default `gh pr list --json number,files`). If that lookup fails, the run writes no cards (fail closed).
- The split prompt asks for the files of each card and for a sudo plan in any card that needs root.

## Why
Option 2 would copy the run, limits, STOP-ALL and card-creation code the router already has and tests. A cap on cards, not runs, is what limits a board flood. Outside a P0 the writer does nothing yet; that part is a follow-up card.
