# RCA 0227: a new clock job overflowed the slow-lane budget (#4909)
<!-- Index: RCA 0227 new clock job overflows lane budget || PR 4321 failed test_real_dir_fits (#4909) -->

- Symptom: PR 4321 added a 60 s job to user-jobs.d; run-local-tests failed only test_real_dir_fits. Fourth repeat (PR 4304, #4837, #3955). At main the slow lane is 4 jobs, sum 2400 s, /4 + max = 1200 s, limit 900 s; it is already over, so any addition fails.
- Cause chain: the author picked the lane by habit; the budget test runs only at push, so the rule was seen after two CI rounds; the fix runs trimmed timeouts (lesson 4528 says that fails).
- Fix: the job takes 0.4 s, so it runs inline in the fast lane (every 15, timeout 10), no launcher needed. Lane limit untouched.
- Prevention: the README of user-jobs.d now lacks the job; lesson 4528 already says to run tests/clock/test_user_jobs_budget.py before choosing a lane. Card #4876 (blind log) owns the wider fix.
