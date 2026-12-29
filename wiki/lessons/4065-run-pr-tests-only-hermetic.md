# Lesson: run PR tests only through tools/run-local-tests, never with plain bash (#4065)
<!-- Index: Lesson 4065: run PR tests only through run-local-tests || a hand loop filed 14 real cards -->
Topics: testing

To check PR 3603 quickly, the manager ran 7 of its tests in a plain `bash "$t"` loop from the PR worktree. One router test ran the real tools/file-standing-card, because it does not set `ROUTE_STANDING_CMD`. That filed 14 real P4 cards and one label on the board in 3 minutes. tools/run-local-tests would have swapped HOME for a temp dir, so gh would have had no login and the write would have failed. A plain run keeps the real HOME, the real gh login and the real board config. Tests fake their outside tools only when an env var says so, so a test that forgets one var writes to the real board ([RCA 0040](../rca/0040-tests-leak-to-real-board.md)).

Rule: from a PR worktree, run `tools/run-local-tests` (with no args it picks the tests for the changed files) and keep its output with tools/keep-output. Never run a test file directly on a host that has a gh login, also not inside a helper script.

Check: after a test run, `gh issue list -R "$REPO" --search "created:>=YYYY-MM-DD"` (today's date) shows no new card that you did not file.
