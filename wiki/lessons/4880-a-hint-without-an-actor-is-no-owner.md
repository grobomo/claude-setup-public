# Lesson: a facts hint that names a role ("planner: fold or file") with no job and no trend leaves the backlog ownerless (#4880)
Topics: planner

Decision 0343 bounded the filer and pointed the leftovers at "the planner". Nothing ran for them, and the count had no trend, so it grew for days. Give every skipped class a bounded job, and alarm on growth, not on size.
Check: tests/test_drain_delegate_backlog.sh; the facts line shows "BACKLOG GROWING" when the count rose.
