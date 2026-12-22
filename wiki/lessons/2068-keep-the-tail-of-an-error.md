# Lesson: cut an error message from the front, not the end (#2068)
Topics: shell-and-scripts testing

A traceback ends with the cause. `stderr.strip()[:200]` keeps the "File ..." frames and drops the error line (qa-notes failed 55 times with no reason in the log). For our own Python tools use `tools/tail_error.py error_tail()`: the last 3 non-empty lines, max 300 chars. For gh (one short line) the head is fine.

**Lesson:** when you truncate a log line, ask where the information sits: the head for one-line errors, the tail for tracebacks.
