# Lesson: a "quiet run writes no line" test must start from an empty master log, because the writer folds repeats (#2985)
Topics: testing wiki-and-docs
<!-- Index: Lesson: master-log quiet-run test needs a clean log (#2985) -->

The master-log writer folds a repeat of the same part/kind/subject inside a
window instead of adding a line. A test that counts lines after a first run
that already wrote one cannot see a second line from a mutant (the mutation
"also log when nothing was removed" survived). Remove `MASTER_LOG_DIR` before
the quiet run, then assert zero lines. Find this by running the mutation, not
by reading the test (`tools/run-mutation`).
