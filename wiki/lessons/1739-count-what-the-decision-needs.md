# Lesson: before acting on a count, check how it was made: limits, per-file lines, and whether it counts what the decision needs (#1739)
Topics: shell-and-scripts board-and-github
<!-- Index: Lesson: before acting on a count, check how it was made (#1739) -->

Three counts in one evening were wrong or nearly so:
- `gh issue list` returned exactly 30. That is its default limit (`gh issue list --help`: "default 30"). With `--limit 500 --json number --jq length` the real count was 203.
- `grep -rc PATTERN DIR` prints a line for every file, the zero ones too. `grep -rl` lists only the files that match; count those.
- 148 old p0-of-1420 cards had the worker-ok label, so I drafted a warning for the user: "Resume would start 148 old cards". But the router starts a card only if it is Queued, worker-ok and not blocked. Counted that way the answer was 0: 189 of the 203 were already in Verify. The warning was never posted.

Check: a count equal to a round default (30, 100, 1000) is truncated until proven otherwise. Count with the same rule the system uses (column and labels), not a label total.
