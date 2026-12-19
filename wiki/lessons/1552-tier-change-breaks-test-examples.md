# Lesson: before moving a path out of a protected list, grep the tests for it as an example (#1552)
Topics: testing workers

Moving tools/route-prs from tier S to tier P broke 30 tests in three other suites (route-merge-green-prs, guard carry, processes): they used it as "any protected file" with the real checker. Before changing which tier a path is in, run `grep -rn PATH tests modules/*/tests` and switch the examples to a path whose tier stays the same (here tools/hand-merge-pr), then run every caller's suite, not only the checker's.
