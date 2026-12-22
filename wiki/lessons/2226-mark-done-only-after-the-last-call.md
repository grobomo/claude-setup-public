# Lesson: mark a job done only after its last call succeeds, and give each earlier side effect its own mark so a retry repeats only what failed (#2226)
Topics: shell-and-scripts testing

The gsu watcher called `secretary gsu-done` without checking it, then added the run to its seen set. A refused call (text over the 300-char limit) left the pending step open forever. Fix: check the result, keep the run out of seen on failure. The failed path also queues a gsu-fail item first, so a retry would have queued it twice; a `RUNqueued` mark stops that, like the per-issue note marks.

Also: a free-text field sent to a tool with a length limit needs a cap on the sender side ("first cards and N more").
