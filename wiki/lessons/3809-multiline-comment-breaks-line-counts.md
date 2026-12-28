# Lesson: a comment that gains a marker line breaks tests that count log lines, so count the posts, not the lines (#3809)
Topics: testing workers

Context: #3809 added the send-back marker `<!-- manager: changes -->` as a second line of the merge sweep's red-CI comment. The fake secretary logs each post to say.log, and the old check `says 1` counted lines (`wc -l`), so one post now read as two and "red CI: one comment" failed.

Rule: when a test asserts "posted once", count the lines that start a post (`grep -c "^say "`), not all lines. A text that may grow a marker or footer then keeps the test true.

Also: a fixture helper may hide a state. `ci in_progress` in tests/lib/merge-green-setup.sh still writes `status: completed`, so it is a failure, not pending. Write the check-runs JSON with `status: in_progress` to test real pending CI.
