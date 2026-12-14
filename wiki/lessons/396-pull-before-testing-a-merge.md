# Lesson: pull the live tree before testing a merged change (#396)

PR 183 (`board verify` refuses a card without test steps) was merged, but the live checkout was 2 commits behind. I ran the user's test line `board verify 1` on the old tool, and it did what it used to do: it moved card #1 (closed, retired) to Verify and reopened it. I put it back by hand (close, then move to Done).

Two fixes in one: test against the code you mean to test, and do not test with a real card number. A test step that changes the board needs a card that does not exist (`board verify 99999`) or a test board.

Second point: the user tests on a phone and runs server commands only through gsu. Test steps for the user are phone steps (open X, expect Y). Server checks are mine to run.

Check: `git log -1 --oneline` shows the merge commit before the test; the test card number returns "not found".
