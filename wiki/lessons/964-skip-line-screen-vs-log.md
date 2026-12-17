# Lesson: a skipped step must not echo its command on screen, and a "no FAILED" test must read only that line (#964)

A clean gsu run looked like failures (#559): the screen said `step 3 skipped (...): echo QUEUE-RESULT 715 FAILED`, because the skipped fallback's own text holds the word FAILED. The screen now prints a plain "not needed" line; run.log keeps the old line byte for byte because the audit scripts parse it.

The plan is also shown before the yes, so the word still appears elsewhere on screen. A test that greps the whole output for FAILED would fail for the wrong reason. Pick out the one line (`grep 'step 2 '`) and assert on that.

Check: test 28b in modules/claude/sudo-window/tests/test_claude_sudo_window.sh (CI only: needs root).
