# Lesson: put the numbers a fixer needs in the assertion message, not in stdout (#4876)
Topics: testing
tools/run-local-tests shows a failed suite only as FAIL lines plus AssertionError lines, each cut at 200 chars; stdout is dropped. A budget-style test must fail with `self.fail(one line with the numbers and the fix hint)`, or fix runs guess (RCA budget-test-hides-its-numbers).
