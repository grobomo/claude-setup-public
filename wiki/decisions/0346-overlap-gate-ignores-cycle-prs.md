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
A and B, in tools/unblock-cards (after_pass and unblock). Fail closed: an unreadable PR list ignores nothing. C added in #5040 (tools/unblock-cards stall_note: a note once when every open After: PR is idle 2 h; it does not lift, the manager decides); D rejected as too heavy.

## Why
Smallest rule that removes both known cycles and keeps every plain overlap hold. Research: no Reddit access here; Reddit-query lines are in the PR body (rule 7). Topic + github search (#5040, web search engine, one query): only small libraries for wait-for graphs: jtwfg and jtrag (Java, github Petikoch), the waremax-map and async-inspect Rust crates. None is a job scheduler with cycle detection, and all are code libraries we would have to feed with edges parsed from free text. That supports rejecting D and keeping A+B (rules) plus C (a note). Wikipedia (Wait-for graph) notes a cycle means deadlock only for AND-waits; an OR-wait needs a knot, so a plain cycle check could misjudge. Reddit: not read (no access).
