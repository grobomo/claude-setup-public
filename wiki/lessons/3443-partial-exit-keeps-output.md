# Lesson: a partial-result exit code (1) must keep stdout; only a hard failure drops it (#3443)
Topics: planner
Gotcha: a generic run() that raises on any non-zero exit throws away good rows. Let the caller list its OK codes and read stderr for the warning.
