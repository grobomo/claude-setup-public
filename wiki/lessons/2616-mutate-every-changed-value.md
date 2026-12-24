# Lesson: when a fix changes a value in two places, mutate each one, not just the first (#2616)
Topics: testing workers

PR #2306 (card #2613) raised the 30 min audit job and the clock-user-jobs runner cap in run-cleanups.sh from 15m to 50m. Its mutation only reverted the manifest value, so nothing showed that the runner line was guarded.

Follow-up mutation (card #2616): set the runner line back to `clock-user-jobs 900 15m`. Result:

- `tests/clock/test_user_jobs_budget.py`: FAIL test_timeout_parsed (900.0 != 3000) and FAIL test_real_dir_fits.
- `modules/monitoring/cleanups/tests/test_cleanups.sh`: exit 1, `FAIL clock-user-jobs: period 900, user-jobs.d (#2536)`.

Restored: both pass (budget 2730s, limit 3000s).

Rule: list every value the diff changes, and give each one a mutation that a named test catches.
