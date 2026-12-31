# 0321: supply-fix delegate keys go right after user keys
<!-- Index: 0321 supply keys first || extends 0310 option (c), #4570 -->
Topics: workers

Status: accepted. Extends 0310 (option c); does not change it.

## Context
RCA 0127: a supply fix waited behind older plain delegates. 0310 chose (a) and left (c) open.

## Options
- Sort once in the collector (chosen): user keys, supply keys, rest, each in file order. Both readers (p0_step.py pick, start-planner-run) already take feed order.
- A second sort in each reader: copies drift.
- A new priority value in tools/delegate: old rows need a rewrite.

## Choice
Collector sort. A supply key is a delegate whose text holds one of SUPPLY_WORDS (p0-support:, follow-up of #4434, start-planner-run, p0_step.py, route-cards-to-workers, route-start, check-claims, claim_gate.py, claim gate). Heuristic: a plain key that names these words also jumps ahead; it costs one place in the queue.

## Undo
Revert the PR; feed order is file order again.
