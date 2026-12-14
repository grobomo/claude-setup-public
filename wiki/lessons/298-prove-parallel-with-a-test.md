# Lesson: prove "works in parallel" with a test, not a fix alone (#298)

#271 already made the comms-app suite pick free ports, so the fix in card #298 was done. What was missing was proof. `tests/test_parallel_runs.sh` starts two suites at once and needs both to pass 0 failures. Check that such a test can fail: with `TEST_PORT=28089` (same port for both) it reports 136 and 7 failures. A fix with no test can quietly regress.
