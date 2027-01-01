# Plan: one source of truth for assignment; alarms only on faults (#1420)
<!-- Index: One source of truth for assignment; alarms only on faults (#1420) || building, ADR 0124 -->

Status: building 2026-12-31, S2 on: routes is the code default (#4493); 2026-12-29, S6a: check counts only faults, not normal states (#4162). Next cards: (3) five agents read tools/assignment (planner done, #4325; router, session facts, receptionist pending), (4) worker reads it at start. Planned 2026-12-18 (reviewed once; S0 is #1422). Decision: [0124](../decisions/0124-assignment-has-one-writer.md).

## Goal
`routes.db` is the only truth for worker -> card. The board's Now, the status lines and the comms app read it. An alarm fires only on a fault.

## Why earlier fixes failed (research, 2026-12-18)
- Alarms: each fix moved a threshold, key or cap (#1067, #684, #1064, #1065, #1172-1180, #1283, #1368). None defined a fault. "OLD PR" was 97% of 2759 alarm events in 24 h; approved PRs age by design in the one-at-a-time merge queue.
- Idle: "idle" folds 6 causes (no startable card, blocked, parent of open sub-cards, manager-labelled, paused, error). In 398 router ticks the router's `why()` was right each time; the gap is card supply, and the alarm cannot tell starved from fault.
- No Now card: the router writes Now only indirectly: each tick `route-act status` writes a task line, then `board sync-now` derives Now from task lines (fresh 900 s) plus the 0094 grace period. Any stale line demotes the card. About 7 stores disagree; RCA 0014 said the first fix did not remove the other writers.

## Writer inventory (Now / Agent / assignment)
- router tick: task line,
  sync-now, fix_agent
  (tools/route-cards-to-workers)
- route-act status/move/release:
  task line, moves (tools/route-act)
- tools/doing: task line, sync-now
- board sync-now / focus: promote
  and demote Now (tools/board)
- record-claude-status.py: set_task,
  now_numbers, owner
- check-status-now, status-now health:
  read task lines (0094)
- Stop hook board-matches-work:
  reads task lines (work hooks)
- comms app (4 consumers): patches
  over the mismatch
  (serve-comms-app.py)
- manager task line: only Now source
  with no route row (tools/doing)

## Design
1. `routes.db` is the only truth: read-only view `assignment(worker, card, state, since)`.
2. `sync-now` treats "card has a running routes.db row" as fresh (extends the router-wins rule, #1303). Task lines become display text. Manager cards (label `manager`) keep the manager's task line, the one exempt source.
3. Worker states: working, waiting-review, waiting-ci, no-startable-card, paused, error, stopped, orphan, unknown (remote host unreachable; never "stopped").
4. Alarm = fault only: error, hung, router dead, unreviewed PR older than X, merge-queue head stalled (approved + CI green > N min, no merge), or "startable card exists and a worker is free". One item per fault (dedupe key per PR, hours stripped). Approved PRs waiting in the queue are a state.
5. Consistency check each tick: board Now vs `routes.db`, ignoring routes younger than GRACE_S. Log line + counter file. Then the comms-app consumers move to the view one by one.

## Phases
1. **S0** this ADR and plan (#1422).
2. **S1** (after S0) read-only `assignment` view and `worker_state()`; table test over every state incl. remote-down and orphan; replay test against the router's per-tick log. No router changes.
3. **S2** (after S1) flag `ASSIGNMENT_SOURCE=tasklines|routes` (default routes since #4493; tasklines = rollback): with routes, sync-now keeps a card in Now while it has a running row. Test: kill the router between route-start insert and the Now write; next tick repairs. Rollback = env flip.
4. **S4** (after S1) alarm taxonomy per design 4; fixture of the real shape (approved PRs > 4 h in queue) gives zero alarms; unreviewed old PR gives one alarm; stalled head gives one alarm.
5. **S5** (after S4 and S2) NO CARDS only when a startable card exists, using the router's own startable predicate (shared function). Test: Queued with only blocked/parent/manager cards gives no alarm.
6. **S6a** (after S2) consistency check, report only, with counter file.
7. **S6b** one PR per comms-app consumer, after the flag is on routes for one day with 0 mismatches.

Serialized on purpose: S2 and S5 touch route-cards-to-workers; S4 and S5 touch check-office.py / worker-alarm.

## Risks / rollback
Router and watchdog are protected paths: each slice needs a manager OK. Each slice is one revert; S2 behaviour is an env flip. The old task-line path is removed only in S6b+, after the one-day zero-mismatch gate.
