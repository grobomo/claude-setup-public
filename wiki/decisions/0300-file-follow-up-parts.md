# 0300: follow-up parts named in a spec get a card (#4361)
<!-- Index: 0300: Follow-up spec parts get a card || proposed -->
Topics: workers wiki-and-docs

Status: proposed (accepted when merged)

## Context
See the RCA wiki/rca/0102-spec-parts-never-filed.md: #3950 and #4162 named later parts, part 1 merged, no cards. The planner reads only "## Phases" (decision 0097).

## Research (rule 7)
- Official docs (GitHub docs "creating issue dependencies", changelog 2025-08-21): sub-issues give a parent with child progress; "blocked by" links mark an issue Blocked on boards, `is:blocked` filters it, and the API and gh CLI (changelog 2026-06-10) can set both. Tasklists are being replaced by sub-issues.
- Other trackers (Asana, Jira, Zapier templates, vendor forums, not Stack Exchange: a search found none): they create the next task by an automation when one completes, or from a template when a phase starts. That is the "on merge" and "at spec time" shapes below.
- GitHub search: Spec Kit "tasks to issues" and spec-to-issue skills create issues from a spec file with a duplicate check; none is a merge-time check. Any would need rule 6 review; we do not need one, the logic is small.
- Reddit (community opinion, untrusted): the summarizer for r/projectmanagement returned nothing useful. No comment described tracing spec phases to tickets; the closest advice was explicit owners, dates and written commitments. Some comments were promotional. It does not change the choice.

## Options
- A. At spec time, file every named part, blocked on part 1 (blocked-by link, or a "waits on #N" line that the router already understands).
- B. On merge of part 1, a check reads the spec, finds parts with no card and files them.
- C. A session-facts line counting named-but-unfiled parts (detect only).

## Choice
A, with C as its proof signal. Not B.

## Why
- A makes the card exist from day one, so nothing depends on a later event and the board shows the whole job. It fits 0097: the parts are the "## Phases" list, so the planner already cards them.
- B needs a parser for prose and a trigger that can itself fail silently, the same failure as today one level up.
- C alone only reports. As a signal it is cheap and proves A works: a count above 0 means a spec escaped.
- Cost of A: cards that wait. They must be blocked, not queued, so workers do not start part 2 early.

## Build (its own card, after this merges)
Files it would touch:
- tools/plan-phases-lint (or the lint named in wiki/plans/README.md): fail a plan whose text says "later card", "Next cards" or "Parts N-M" while "## Phases" lacks those parts.
- the planner (refill-backlog-from-plans.py): card every phase, mark all but the first blocked on the part before it.
- the session-facts script: line "named-but-unfiled parts: N".
- wiki/plans/README.md: the rule. Tests beside each tool.

Test plan: a fixture plan with 3 phases gives 3 cards, 2 blocked; a fixture with "Parts 2-4 follow" and a 1-phase list fails the lint; the facts line counts 1 for it and 0 after the fix. Mutation: drop the blocked marker; the planner test must fail.

## Not in scope
Filing the #4162 parts and the #3950 button.
