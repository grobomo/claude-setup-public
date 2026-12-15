# Lesson: a run-once-per-period guard needs its own mutant (#517)

Lesson: for a timer wrapper that must act once per ISO week, the
state file is written only after success. A failed draft does not
mark the week, so a manual re-run can still hand over the real draft.
Test both: same week twice (no duplicate) and failure then success.
Mutants: drop the week check, drop STOP-ALL; each fails a named test.
Gotcha: a sed mutant can break shell syntax; then every test fails
for the wrong reason. Check that exactly the expected tests fail.
