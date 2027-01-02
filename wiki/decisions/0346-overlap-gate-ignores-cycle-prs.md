# Decision 0346: the After: gate ignores PRs that wait on the card (#4900)
<!-- Index: Decision: After gate ignores cycle PRs || #4900 -->
Topics: workers board-and-github

## Context
RCA 0227: After: holds created cycles (card waits on PR, PR waits on card).

## Options
- A: never hold a takeover card on the PR it takes over (title "Take over PR N").
- B: skip an After: PR whose body says it waits on this card ("After: #N", "waits on #N", "blocked on #N").
- C: a router note when an After: PR has not moved for 2 h (flag only; later card).
- D: a full wait-for graph with cycle detection. The textbook approach to deadlocks (general knowledge, not looked up), but the edges live in free text and it needs a graph store for two cases.

## Choice
A and B, in tools/unblock-cards (after_pass and unblock). Fail closed: an unreadable PR list ignores nothing. C is left for a follow-up; D rejected as too heavy.

## Why
Smallest rule that removes both known cycles and keeps every plain overlap hold. Research: no Reddit access here; Reddit-query lines are in the PR body (rule 7). Not yet checked: topic + github search.
