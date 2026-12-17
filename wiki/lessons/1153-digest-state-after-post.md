# Lesson: a periodic report saves its "last run" only after the post succeeds (#1153)

- A timer job that reports "since last run" must write the last-run time (and any snapshot it diffs against) only after the post worked. Otherwise a failed post silently drops the window.
- Missed runs then need no special code: the window starts at the last success, so a down server just gets a longer window.
- Show an unreadable source as a line in the report, not as a skipped section: silence looks like "nothing happened".
- A diff-based source (board columns) needs a stored snapshot; keep the old one when the read fails.
