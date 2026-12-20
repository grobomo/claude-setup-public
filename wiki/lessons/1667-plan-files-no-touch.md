# Lesson: a path named as "do not edit" is not a path the plan edits (#1667)
Topics: board-and-github workers

The split prompt tells writers to avoid files of open PRs, so they write "do not edit tools/x". plan_files() read every path as an edit, so the overlap check dropped the card (P0 #1420).

- A "Files:" line or "## Files" section is the plan's own list: use only it.
- Without one, skip clauses (split on `;`, newline, sentence end) with "do not edit", "don't change", "not touch", "untouched".
- **Lesson:** when a prompt asks writers to name things they avoid, the reader of that text must understand the negation.
