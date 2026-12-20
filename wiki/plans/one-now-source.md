# Plan: one source of truth for "Now" (#219, #166)
<!-- Index: One source of truth for Now (#219) || done -->

Issues: #219, #166 (duplicate of #219).
Status: done 2026-12-12 (awaiting user check on #219).

## Problem

The todo app's Now group reads the board's Now column, while the
status line reads each Claude's task file. Several writers set the
column (`tools/doing`, the secretary's hand-off, manual
`board move N Now`), and claude2's task never reaches the board.
So the two drift apart.

## Choice

The task lines are the single source of truth. "Now" = the issue
numbers at the start of every fresh task line (all status dirs;
fresh = the Claude's step line is at most 15 min old, the same rule
the status line uses, so an idle Claude has nothing in Now).

1. One rule, one place: `record-claude-status.py --now` prints
   `N NAME` for each such number. Everything else calls it.
2. `board sync-now`: sets exactly those cards to Now (Agent field =
   NAME); every other Now card goes back to Queued (or Verify/Parked
   if it came from there, #132). Idempotent.
3. `tools/doing` and the secretary (hand-off, resume) call
   `sync-now` instead of `focus N`. `doing ""` also syncs (clears).
4. `board move N Now` is refused with a hint to use `tools/doing`.
5. The app overrides each issue's status from `--now`: listed ->
   Now, a stale Now -> Queued. The page is right even if a board
   write failed.
6. The wake timer runs `sync-now` when it refreshes the snapshot
   (backstop for claude2, who cannot write the board).
7. Extra status dirs: `CLAUDE_STATUS_DIRS` (env, or the same key in
   board.env), as the app already uses.

## Tests

- `--now`: two dirs with fresh task lines -> both numbers; a stale
  step line -> its number is left out; a hand-off line with two
  numbers -> both.
- `sync-now`: wanted cards -> Now, an extra Now card -> Queued.
- `move N Now` refused.
- App: status says #1, board says #2 Now -> list shows #1 Now and
  #2 Queued.
- Mutation: drop the extra dir, or the freshness check -> a test
  fails.

## Not doing

A daemon: sync runs whenever a task line changes, and once per wake
refresh as a backstop.
