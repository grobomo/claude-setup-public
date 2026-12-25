# Lesson: a fake gh that ignores --json fields cannot catch a dropped field (#3117)
Topics: testing workers
<!-- Index: Lesson: a fake gh must honor --json fields (#3117) -->

The review test's fake `gh pr view` printed the whole saved JSON whatever fields were asked for. A mutation that dropped `comments` from the field list therefore passed every test. The fake now keeps only the requested keys, so the mutation fails the send-back test.

Check: mutate the field list of the real call (tools/run-mutation) and see a test fail.
