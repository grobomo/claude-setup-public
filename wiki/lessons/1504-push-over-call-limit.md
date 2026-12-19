# Lesson: a push that runs 10 min of hooks must go in the background (#1504)
Topics: workers testing

The pre-push hook runs tools/run-local-tests; hot files map to about 60 suites and took over 9.5 min, so a foreground push hit the 10 min per-call limit and was killed. Run `git push` with Bash run_in_background: true and wait for the notice. Never --no-verify. run-local-tests now prints "N suites, ETA" and logs seconds per suite in ~/.cache/run-local-tests-times, so slow suites can be found with `sort -rn`.
