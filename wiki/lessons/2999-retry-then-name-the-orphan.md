# Lesson: when a two-step create fails after step one, retry step two once, then name the half-made thing (#2999)
Topics: board

`tools/board add` creates the issue, then puts it on the project. When the second step failed, `gh()` died and left an open issue with no card and no `card.opened` line (#2990 to #2992): nobody knew it existed.

- Fix: retry the failed step once (most gh failures are a transient 502), then print `board: #N made but not on the board` and exit 3, a code callers can tell apart from a plain failure.
- Do not write the "opened" log line for a half-made card: the log would claim a card that is not there.
- Pattern: any create-then-attach flow (issue + project item, file + index) must say which half exists when it stops.
