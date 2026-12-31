# 0315: One override list: STATE_DIR/ASSIGN, shown on a board (#4454)
<!-- Index: 0315 Assignments board, ASSIGN is the only P0 override || amends 0236, supersedes spare-assign and borrow of 0261/0254 -->
Topics: workers

Status: accepted, 2026-12-30. Part of #1728. Amends 0236; supersedes the spare-assign step of 0261 and the borrow step of 0254.

## Context
User (2026-12-30): only a specific assignment (e.g. claude6 to #1199) may override the P0, kept on one central board, with rules against drift. Borrow (0254) and spare-assign overflow (0261) let an unassigned worker start a non-P0 card under a P0: a second, hidden override.

## Choice
- STATE_DIR/ASSIGN/WORKER (tools/assign-worker) is the single override list.
- Under an open P0: no assignment -> only P0 cards; assigned -> only card N or assign-of-N cards. No borrow, no overflow (both stubs return False in Router.may).
- A running card the rule does not allow is "drifting": the router refuses to start it, worker-alarm raises DRIFT.
- tools/assignments-board is a read-only view (not a routes.db table, so it cannot drift from router state): one row per worker from ASSIGN, P0, routes.db and card labels. The comms app and SESSION FACTS show one line per worker.

## Why
One list is easy to see and undo. A view has no second copy to go stale (lesson 463).

## Cost
A standby worker sits idle when no P0 card is startable; the manager must plan more p0-of-N cards or assign it.
