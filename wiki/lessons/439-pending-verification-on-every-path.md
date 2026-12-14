# Lesson: a card with pending test steps goes to Verify on every path (#439)

`board verify` moved a card to Verify, but `secretary say` with the ok|problem marker (test steps) took the generic "question -> Waiting on user" path, so the card sat in the wrong column. When a state rule is enforced in one command, find every other command that can create the same state and handle it there too. say() now calls `board verify --no-test` for the test marker.

No loop: `board verify --no-test` posts nothing (post_test_steps runs only when steps are given), so it never calls say again. Test 38b in tests/test_board.sh runs the real board with a logging secretary stub.

Check: `grep -n "ok|problem" tools/secretary tools/board`, then run tests/test_board.sh.
