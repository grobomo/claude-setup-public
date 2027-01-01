# 0344: an assigned worker whose PRs are all held may take P0 cards (#4874)
<!-- Index: 0344 Assigned worker, all PRs held -> P0 cards || accepted, narrows 0315, consistent with 0314; RCA 0217 -->
Topics: workers

Status: accepted 2027-01-01. Narrows 0315. Part of #1728.

## Context
RCA 0217: claude6 sat 982 min "assigned to #1199" while its only PR was held. 0314 ended borrowing because it hid P0 starvation.

## Options
1. Drop ASSIGN when held: loses the user's assignment.
2. Any card: borrowing again (0314 forbids).
3. Keep ASSIGN, name the holds, allow P0 cards only while every open PR of N is held (chosen).

## Choice
Option 3. Holds: fix cap spent (a PR sent back with no push ends here), Reddit question open, approved and waiting. With no open PR the assign-step path is unchanged. Under no P0 nothing changes.

## Why
The worker's own card cannot move, so idle time helps nobody. P0 work is what 0314 wants; DRIFT already allows it.

## Undo
Revert the PR; may() returns to 0315.
