# Lesson: when folding tests into one list, keep each old test's match strictness as a column, or the fold forces unrelated doc rewrites (#2427)
Topics: shell-and-scripts general

The list test (#2407) wants each part name in a bullet head. The six per-module tests it absorbed only wanted the name in backticks anywhere. Adding them with the strict rule gave 75 failures in 11 READMEs. An optional 4th LIST column (`any`) kept the old rule, so the fold stayed a test-only change.

Mutation gotcha: dropping a line only fails the test if that line is the only mention of a part. Pick a line whose name appears once (`grep -c`), or the "not caught" is a false alarm.
