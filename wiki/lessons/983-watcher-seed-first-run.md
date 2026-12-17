# Lesson: a watcher that feeds a queue must seed its seen-set on the first run, and write state only after a good API call (#983)

The CI failure watcher lists the last 50 failed runs. Without seeding, its first run would queue all old failures as news. Without "no write on error", a failed first call would create an empty seen-set, and the next good call would flood. So: no state file means seed without queueing, and any error leaves state untouched. Write the queue before the seen-set so a crash causes a retry, not a lost failure.

Check: `bash modules/claude/role-agents/tests/test_watch_ci_failures.sh` (first-run and error cases).
