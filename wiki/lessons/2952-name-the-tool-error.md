# Lesson: when a helper fails, show its own stderr and exit code instead of guessing a cause from the exit code (#2952)
Topics: board-and-github shell-and-scripts

`tools/doing` turned every non-0/3/4 answer from `board is-open` into "not an open card". On a worker whose token cannot read the board repo, gh said "Could not resolve to a Repository", board mapped it to exit 1, and doing refused open cards with a false reason.

- Capture the helper's stderr and print it with the exit code; keep a guessed message only for the one code that means it.
- Split "the container is unreadable" (no access, wrong REPO) from "the item is missing": the first is "could not check" (3), not "no such card" (1).
- Test: `tests/test_doing_board_error.sh`.
