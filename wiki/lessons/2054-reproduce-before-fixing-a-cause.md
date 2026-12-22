# Lesson: when a sandbox cannot reproduce a live failure, ship the logging that names it, not a guessed fix (#2054)
Topics: testing board-and-github

The merge sweep logged `board verify #N failed (rc 2)` 7 times. rc 2 from tools/board is a refusal, and most refusals come from the secretary (`die(..., 2)`), but the sweep threw stderr away (lesson 704), so the log never said which one. PR 1791's real body, run through board's test-steps path and the real secretary with a fake gh, passed (rc 0) on current main. So the cause is live-only state (an issue lookup, a re-ask row, an older deployed copy), and a "fix" guessed from the sandbox would be a fix for nothing.

Rule: reproduce first. If the sandbox passes, keep the passing case as a regression test, make the failing call log its first stderr line, and say in the PR that the cause is still open. The next failure then names it. Source: tests/test_merge_sweep_verify_stderr.py.
