# 0017 Todo board: GitHub Projects, issues are the cards
<!-- Index: 0017 Todo board: GitHub Projects, issues are the cards -->

Status: accepted (user chose by granting the `project` scope,
2026-12-06 23:14; Claude in charge of approach). Open: which items go
on the board (plan question 3).

## Context
The user reads on a phone and lost track of what Claude works on
("a lot of text"). Wanted: a glanceable board like Trello, synced
automatically, where new cards become work for Claude.
Plan and research: [todo-board-sync](../plans/todo-board-sync.md).

## Options
A. Trello two-way sync: user knows it; needs a new account/token,
   a sync service, conflict rules.
B. GitHub Projects (chosen): issues are the cards; no new account,
   no new secret, no third party; GitHub phone app shows Projects
   (user, 20:37); fits the issue workflow (decision 0001).
C. Read-only claude.ai page: quick, but the user cannot add cards.

## Choice and why
B. No sync layer to break: Claude reads and closes the same issues
the user sees. Cost: the `project` scope on Claude's gh login
(read/write on the user's Projects; repo scope it already had).

## Consequences
- Board is private (checked with `gh project view`, field `public`).
- wiki/todo.md becomes a generated snapshot of the board once the
  import is done (after question 3).
- Undo: `gh project delete`, and `gh auth refresh -r project`.
