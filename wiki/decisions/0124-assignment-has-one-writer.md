# 0124: assignment has one writer: routes.db (#1422, part of #1420)
<!-- Index: 0124 Assignment has one writer: routes.db (#1422) -->

Topics: workers board-and-github

Status: accepted 2026-12-26 (#3402 backlog sweep: main implements it, tools/assignment.py:19); was proposed. Supersedes the task-line parts of [0094](0094-now-grace-period.md) (Now follows task lines; the grace period applies to task lines). Updates [RCA 0014](../rca/0014-now-column-four-writers.md). Plan: [assignment-one-source](../plans/assignment-one-source.md).

## Context
"Who works on which card" is stored in about 7 places: task lines, `board sync-now` and `focus`, `record-claude-status.py`, the router tick, `route-act`, `tools/doing`, and four comms-app consumers that patch over mismatches. RCA 0014 found the same thing in December: the first fix "tied ONE writer ... did not remove the others". 0094 then added a 30-minute grace period on top of the task-line rule, which hides stale lines instead of removing them.

The alarms built on this (idle, no Now card, OLD PR) cannot tell a fault from a normal state. Each earlier fix moved a threshold, key or cap (#1067, #684, #1064, #1065, #1283, #1368) and none defined a fault. In the research for #1420, "OLD PR" was 97% of 2759 alarm events in 24 h, though approved PRs wait by design in the one-at-a-time merge queue (0114).

## Options
1. Keep task lines as the truth and tune thresholds again. Rejected: this is what failed repeatedly.
2. Make one more writer agree with the others (the 0007 fix). Rejected: RCA 0014 shows it does not hold.
3. One truth: the router's `routes.db`. A read-only view `assignment(worker, card, state, since)` answers worker -> card. Task lines become display text.

## Choice
Option 3.
- A card with a running `routes.db` row counts as fresh for `board sync-now` (extends the router-wins rule, #1303). Only manager cards (label `manager`) still use the manager's task line: the one exempt source.
- Worker states are explicit: working, waiting-review, waiting-ci, no-startable-card, paused, error, stopped, orphan (row exists, pid gone), unknown (remote host unreachable; never "stopped").
- An alarm means a fault only: error, hung, router dead, unreviewed PR older than a limit, merge-queue head stalled, or a startable card exists while a worker is free. One item per fault. A PR waiting in the merge queue is a state, not an alarm.
- Each tick compares board Now with `routes.db`, ignoring young routes, and keeps a counter. The comms-app consumers move to the view one at a time, only after a day with 0 mismatches. The old task-line path is removed last.

Built in slices (see the plan), each one revert, the behaviour change behind an env flag `ASSIGNMENT_SOURCE=tasklines|routes` (default tasklines).

## Why
Alarms need a definition of fault, and a fault needs one agreed fact to compare against. Removing writers works where aligning them did not (RCA 0014, cause 3). A flag and a mismatch counter let us switch with evidence and roll back at once.

## Consequences
- 0094 stays as the record for task-line Now cards until the flag defaults to routes; after that its grace period applies to manager cards only.
- The router and watchdog are protected paths: each slice needs a manager OK.
- Nothing changes in behaviour with this record alone (docs only).
