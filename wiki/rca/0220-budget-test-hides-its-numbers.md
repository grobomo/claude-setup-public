# RCA: the clock budget test hid its numbers from CI fix runs (#4876)
<!-- Index: RCA: budget test hides its numbers || fixed in #4876, part of #1728 -->

Found: delegate dl-77fe7ecd. Third repeat (cards #3955, #4837).

## Symptom
Card #4837's fix runs spent 3 tries on a bare "FAIL: test_real_dir_fits": no job count, sum or limit in the run-local-tests output.

## 5 whys
1. Why did the fix runs not know what to trim? The log showed only the test name.
2. Why? check_budget printed "budget: N jobs, sum ..." to stdout, and the test was `assertTrue(check_budget(...))`, so the assertion message was just "False is not true".
3. Why was stdout not shown? tools/run-local-tests keeps, for a failed suite, only lines starting with FAIL or holding "out:"; the unittest line "FAIL: test_x" matched, so the "last 5 lines" fallback never ran, and the "AssertionError: ..." line was dropped too.
4. Why did that filter exist? It keeps the log short for shell suites, which print "FAIL ..." lines of their own.
5. Why not caught earlier? No test ran a failing unittest through the runner.

## Decision (step 3 of the card)
The runner does not keep every failing test's stdout (long logs, leaks noise). It keeps one more line kind: "AssertionError". A test that wants numbers shown puts them in its assertion message, on one line under 200 chars (the runner cuts there).

## Fix
- tests/clock/test_user_jobs_budget.py: assert_fits fails with the budget line plus a hint naming the 10 s launcher (lessons 3955, 2633).
- tools/run-local-tests: keep AssertionError lines.
- Tests: test_over_budget_message_has_numbers, T65 in tests/test_run_local_tests.sh. Mutants (message dropped, filter reverted) each fail a test.

## System that prevents it
Enforced by: tests/clock/test_user_jobs_budget.py
Proof signal: fix runs on the budget test needing more than 1 try: 0
Check: manual no command measures this signal yet, a person reads it
