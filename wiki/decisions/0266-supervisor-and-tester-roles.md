# 0266: Supervisor and tester are two small read-mostly roles (#3869)
<!-- Index: 0266: Supervisor and tester roles || plan wiki/plans/supervisor-and-tester.md (#3869) -->
Topics: workers testing

Status: proposed 2026-12-28 (worker, part of #1728, supersedes nothing).

## Context
The manager does two jobs by hand: spotting stuck workers and checking that merged work really works. Both stall when the manager is away (see the pinned-worker idle in #3498).

## Options
1. Keep both with the manager. No new parts, but slow and costly in manager time.
2. A general "watcher" agent that can also fix things. Fast, but it widens what a bad run can change.
3. Two roles with narrow writes: a supervisor that only alerts, a tester that only reports a verdict. Plan: wiki/plans/supervisor-and-tester.md.

## Choice
Option 3. Roles write only hub events and card comments, each run is logged in a chained audit file, and a plain-code dead-man alarm watches the supervisor.

## Why
A role that cannot change code or merge cannot break the system, so it can run without the manager. Alerts and verdicts are cheap to review. A merged PR does not prove the fix works, so the tester checks the card's own "Done when" after deploy.

## Added after review (manager request, evidence 1)
- Tester job B uses the todo app in staging with fake data (decision 0237) via tools/run-app-flow.
- Supervisor triggers: a pain case still bad after its runbook, and a twice-daily hub log review (at most 3 improvement cases, with evidence).
- One owner per duty against the as-is parts: see the plan, section "Roles against the as-is parts". No push to the user.

## Later
Cards 2 to 8 of the plan build it. Accept this record when card 2 merges.
