# 0085: admission count cap follows the worker roster (#815)
<!-- Index: 0085: admission count cap follows the worker roster (#815, #816) || accepted -->

Status: accepted 2026-12-16 (manager).

## Context
The admission gate (#660, shadow mode) caps running workers at ROUTE_MAX_RUNNING_CAP, default 3. The #815 shadow report over 24 h: 460 rows, 390 holds, 151 of them "count: running 4 >= 3". Four workers (claude2-5) ran in that window; OOM kills: 0. The default was set when there were 3 workers.

## Options
1. Keep 3. The gate would hold one worker idle when enforced; priority 1 is every worker busy.
2. Raise the fixed default to 4. Breaks again at the next worker (plan more-workers.md).
3. Default cap = roster size; the env var still overrides; the kill switch still wins.

## Choice
Option 3. Memory is guarded by the other rules (ram, swap-in, psi, settle), not by the count.

## Why
The count rule should stop more claims than there are workers, not stand in for a memory check. The memory rules held the swap and OOM data in the report.

## Undo
Set ROUTE_MAX_RUNNING_CAP=3 in the router env.
