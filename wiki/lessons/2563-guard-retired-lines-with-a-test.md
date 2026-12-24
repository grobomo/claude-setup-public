# Lesson: a retired-units.txt line with no test that names it gets dropped by the next PR that edits the file (#2563)
Topics: testing

PR #2247 removed `label-issue-types cleanups.timer 2526` from `modules/claude/continuous-work/retired-units.txt` while cleaning up other lines. No test checked for it, so CI passed and main lost it. The same thing happened to clean-own-tmp (#2556).

Fix: each clock-job test that retires a timer also checks its exact line, using `grep -qx`. A PR that drops the line now fails that job's test. Check it with a `tools/run-mutation` that deletes the line.
