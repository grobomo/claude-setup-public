# 0099: the planner refills when a worker starves
<!-- Index: 0099: Planner refills on starvation || accepted -->

Status: accepted

## Context
2026-12-17 07:00 CST: claude6 idle, Queued empty of worker-ok
cards, 35 plans with unbuilt phases. The planner
(refill-backlog-from-plans.py) adds at most 3 entries per run
(it borrows run-role-agent's MAX_CARDS, a cap for LLM output)
and runs every 30 min. Five workers finish cards faster than
that (claude3 did #1080 and #1082 in under 1 h).

## Options
- A. Shorter timer (e.g. 10 min).
- B. Raise the per-run cap only.
- C. Own cap (one entry per worker) plus the router runs the
  planner when a worker starves and the filer had nothing due.

## Choice
C.

## Why
The planner is a plain script (no LLM, one board list), so
running it on demand is cheap. Demand-driven refill fixes the
starvation itself; a faster timer only narrows the gap and
burns board calls when nobody is idle. The 3-card cap was
meant for LLM output, not for this script.
