# Lesson: prefix a child's output lines, and parse markers with an open/close state (#464)

Follow-up to [106](106-markers-in-shared-log.md). Two cheap defences, one per side. Writer: pipe the child's output through `sed -u 's/^/| /'` into the log, so no output line can start like a marker (POSIX sh: use a fifo, not process substitution). Reader: parse the log as a state machine; a header opens a step, only the matching exit line closes it, and every line in between is output, even one that looks like a marker. The reader fix needs no root and covers old logs (except a forged exit for the same step number, which only the prefix stops).

Gotchas: output with no final newline would glue the next marker onto its line, so add the newline after the step. Make `tail -f --pid` follow the sed process, not the step, or the last lines are not shown. Check: print a fake header and exit line from a step and see whether the audit still says CHANGED.
