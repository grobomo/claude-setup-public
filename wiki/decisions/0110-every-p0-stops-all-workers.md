# 0110: every P0 stops all workers
<!-- Index: 0110 Every P0 stops all workers -->

Status: accepted, 2026-12-17 (card #1143). Decided by the user (comms #1143). Supersedes item 6 of [issue-process-alignment](../plans/issue-process-alignment.md) (the fixed interrupt list, #1123).

## Context
Since #1123 the router stops running workers for a P0 only when the P0 card has the label `gsu-failure`, `ci-red-main` or `security-alert`. Any other P0 was handed out first, but running workers finished their cards. The list came from failure point 2 (stop automation from interrupting workers too often). The user (comms #1143): "when I file a P0 for any reason I want all workers to immediately save their progress and drop current tasks to wait for their tasks on P0".

## Options
1. Keep the list; the user adds a label to each P0.
2. Every P0 stops all workers (the pre-#1123 behaviour); drop the label gate.
3. Stop for every P0 set by the user, keep the list for P0s set by automation.

## Choice
Option 2. Only the user or the manager sets P0 (`STATE/P0`, use-p0-all-hands.md); no automation does, so failure point 2 is already covered by who may set P0, and option 3 adds a branch with no caller. The #467 check stays: a P0 with no `worker-ok` plan is "pending" and stops nobody until it has one.

## Consequences
- Remove `INTERRUPT_LABELS` and `p0_interrupts` from the router; fix the #1123 tests back.
- The three labels are not created; #1143 is rewritten to this change.
- Gap still open: remote workers are stopped but their WIP is not saved (use-p0-all-hands.md, Known gaps).
