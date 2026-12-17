# Lesson: a mutation survives when two conditions overlap in your test data (#1080)

The skip rule was "state is review OR (pr set and state not running)". Every test row with state review also had a PR, so removing the first clause changed nothing: NOT CAUGHT. Fix: one test row that satisfies only one clause (review, empty pr).

Check: for each OR clause, mutate it away alone with tools/run-mutation; a test must fail.
