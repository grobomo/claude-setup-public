# 0241: the planner keeps a buffer of 5 spare cards, up to 10 items a run
<!-- Index: 0241 Planner card buffer: spare 5, cap 10 (#3476) -->
Topics: workers

Status: accepted, 2026-12-27 (card #3476, planner draft dl-e1e72550, part of #1728). Supersedes 0138 only for the spare value (2 -> 5); the rest of 0138 stands.

## Context
The planner asks for NEED = standby workers + SPLIT_SPARE - ready cards, capped at MAX_ITEMS (#3348). With a spare of 2 and a cap of 8, a few fast merges emptied the queue before the next planner run, so workers sat idle (global priority: keep every worker busy).

## Options
1. Keep 2 and 8.
2. Spare 5, cap 10: a deeper buffer, still one reviewable planner draft.
3. No cap: one run could flood the board.

## Choice
Option 2: `SPLIT_SPARE = 5` in tools/worker_card.py, `MAX_ITEMS = 10` in modules/runner/start-planner-run; planner-brief.md and planner-playbook.md say 1 to 10.

## Why
More ready cards covers the gap between planner runs; the cap keeps a run bounded. Undo: revert the PR.
