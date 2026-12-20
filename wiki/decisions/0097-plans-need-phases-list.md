# 0097: open plans need a "## Phases" list (#976)
<!-- Index: 0097: Open plans need a Phases list (#976) || accepted -->

Status: accepted

## Context
2026-12-17 about 06:10 CST three workers went idle with an empty
queue. Standing jobs were not due and the backlog was used up. The
planner (refill-backlog-from-plans.py) said "no unbuilt plan
phase": it reads only a "## Phases" numbered list, and none of the
33 open plans had one (they use "Steps", prose, or checklists).

## Options
- A. Teach the planner to read every plan format.
- B. Convert the open plans to one format, and lint new plans.
- C. Hand-file cards (forbidden except as an emergency, #976).

## Choice
B: backlog entries plans-to-phases-1..4 (worker cards, 8-9 plans
each) plus plan-phases-lint (wiki check + rule in
wiki/plans/README.md). PR 820.

## Why
One format keeps the planner simple and testable; A means fuzzy
parsing of prose. The conversion cards themselves refill the queue
right away, so the fix also ends the idle spell.
