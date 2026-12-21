# Lesson: a mutation "CAUGHT" only counts if the test failed for the mutated reason (#1776)
Topics: testing

A first mutation run printed CAUGHT because the test could not even load the file (an `@MUT@` placeholder that `tools/run-mutation` does not support), not because a check saw the missing journal write. `run-mutation` copies the whole tree and runs the test there, so no path variable is needed. Always read the failure lines (FAIL: names, assertion) after CAUGHT, not just the word.
