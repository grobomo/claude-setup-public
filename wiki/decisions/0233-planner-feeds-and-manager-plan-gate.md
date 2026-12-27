# 0233: The planner drafts P0 cards from all feeds; a hook stops manager Plans (#1728)
<!-- Index: 0233 Planner drafts P0 cards from all feeds; hook refuses manager Plans || accepted, item 7230 -->
Topics: workers

Status: accepted 2026-12-26 by the manager (proposed 2026-12-26). Plan: [auto-p0-cards](../plans/auto-p0-cards.md).

## Context
The user (#1728, 2026-12-26) asked for a gate that stops the manager doing work, and for an automated system that makes and assigns P0 cards. Then 27 of the newest 60 P0 cards were manager Plans. The planner read only the master plan steps, had no evidence to cite, and posted at most 3 items per 30 min. The user then added (item 7235): the planner "needs to be you in automated form", running "as an opus level with max thinking", after it analyzes "all available information and chat history".

## Options
- A. Keep the planner as is; the manager writes fewer Plans by habit. Rejected: a written rule is a preference (#1420 asked for rules a hook enforces).
- B. Give the planner shell and write rights so it can dig itself. Rejected: board text could steer a model that can act.
- C. Code collects keyed feeds into a kept file; a playbook distilled from my own Plan turns teaches the planner my steps; the planner runs Opus at max effort, read-only, over the feeds, playbook, chat history and memories; the manager writes only delegate lines; a hook refuses manager Plans, `--as` posts and code PRs. Chosen.
- D. Adopt an outside orchestrator. Rejected: none found fits the board, claim gate and split (plan, rule 7 section).

## Choice
C, built in the 6 phases of the plan. The gate lands last.

## Why
- Code-only feeds keep the model read-only and give every item evidence the claim gate can open.
- Keys in titles stop twins (lesson 988); the feed key is the `step` that `pick()` dedups on.
- Opus at max effort is what the user asked for; it runs only when workers starve, and each run logs its tokens.
- The hook turns "delegate, don't do" into a checked fact, with break-glass and counts, so overrides stay visible.
