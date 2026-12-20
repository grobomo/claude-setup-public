# Plan: board keeps itself current
<!-- Index: Board keeps itself current -->

Status: done 2026-12-06 (step 4 dropped; see the end).
User: "whats the most resilient way to keep things clean and up to
date without you having to think about it?"

Principle: bookkeeping lives in code driven by events that happen
anyway (commits, CI, background jobs, user comments). A model only
judges what code cannot.

1. Commits move cards: `#N` in a `tools/ship` message -> Now; `done #N`
   -> Done after green CI, with the commit link as a comment.
2. Stop gate (code): a WAITING stop is blocked while Next has cards;
   start the top one or move it to "Waiting on user" with a reason.
3. User comment on a "Waiting on user" card -> back to Now + wake.
4. wiki/todo.md generated from the board (one source of truth).
5. Daily lint (code): cards untouched 3 days, likely duplicates;
   shown at the next stop.
6. Haiku judge only for judgment; its verdicts logged (now invisible).
Order: 2, 1, 3, 5, 4.

## GraphQL budget (added 2026-12-06 21:05 CST)
Seen: the 5000/h GraphQL budget hit 0 at about 20:50 CST (header on a
real call: X-Ratelimit-Used 5000). `gh api rate_limit` showed 3863 left
at the same time, so trust the header of a real call, not that
endpoint. Every `tools/board` call is a full `project item-list
--limit 200`; the wake timer makes one or two every 2 min.
Fix (to do after measuring one call's cost at reset, 21:15 CST):
- wake: detect user activity with REST (core budget, separate):
  issue comments `since` the last check; only then read the project.
- board-snapshot.txt refreshed at most every 10 min, or right after
  a board change Claude made; tools/board reads it for `list`.
- tools/board prints the remaining GraphQL points when below 500.
Done 2026-12-06 22:35 CST: the Stop hook reads Next from the snapshot;
tools/board updates the snapshot on move/add. Still live per stop:
`board news` (~100 points), to be moved to REST (core budget).
Done 2026-12-06 22:40 CST: tools/board uses narrow GraphQL queries
(1 point each); a board read costs ~2 points, not ~305. The REST move
for `board news` is no longer needed for the budget.
Step 1 done 2026-12-06 22:42 CST: `done #N` in a tools/ship message
moves card N to Done after green CI, with a commit-link comment.
Deviation: a plain `#N` does NOT move the card to Now. A passing
mention ("see #32") would pull a finished card back. Claude moves a
card to Now itself when starting it.
Step 3 done 2026-12-06 22:44 CST: `board news` (wake timer and Stop hook) moves a
"Waiting on user" card to Now when the user comments on it, and says
so in the news line.
Step 5 done 2026-12-06 22:54 CST: `board lint` lists cards in Now/Next/Waiting untouched
for 3+ days (LINT_DAYS) and near-equal titles (similarity >= 0.8). The
wake timer runs it once a day into board-lint.txt; the Stop hook shows
it once, then renames it .shown.
Step 4 dropped 2026-12-06 22:54 CST: wiki/todo.md was retired (it only points to the
board), so there is nothing to generate.
Status: all steps done or dropped.
