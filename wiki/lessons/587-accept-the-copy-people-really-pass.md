# Lesson: a tool that reads a log must survive the copy people pass it (#587)

The audit parsed gsu's raw run.log, but a person passed an indented copy (markdown code block). Every header failed to match and every card read "not run": a wrong answer that looked like a real one. Fix: accept the run id, and undo a uniform indent only when no header sits at column 0, so step output can never trigger it.

Check: `tools/approval-queue audit RUNID` and the same on an indented copy print the same lines (tests 38 to 42 in tests/test_approval_queue.sh).
