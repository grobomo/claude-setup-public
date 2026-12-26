# Lesson: a source that needs a service should skip, not error (#3361)
Topics: runner

A feed source that reads an optional service (the hub) logs "skipped (WHY)" and returns no rows, so a down hub is not a feed-error row for the planner.
