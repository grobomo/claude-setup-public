# Lesson: a failed check needs a shorter re-check period than a passing one, or a fix stays "broken" until the next slot (#1025)

Found on #884: the daily `worker-setup-drift` check failed at 16:49, the fix landed at 17:14, and the check passed by hand, but `health.json` kept `fail` until the next daily slot. The app showed the alert, and the Verify card asked the user to confirm a fix the app still called broken. A schedule that suits "is it still fine?" (rarely) does not suit "is it fixed yet?" (soon).

Fix in `run-health-checks.py`: while a check's status is `fail` it is also due 60 min after its last run (capped at its own period), and `--run NAME` runs one check now under the same lock, for use right after a hand fix.

Side find: the bad-argument help printed `__doc__.split("\n\n")[-2]`, which was the RCA paragraph, not Usage. Printing a docstring by paragraph index breaks silently when someone adds a paragraph. Use the last paragraph, or a named USAGE string.

Check: in `tests/test_run_health_checks.sh`, 30a-b: a failed 24h check is not re-run at 59 min and is re-run at 60 min; 30c: once it passes, there is no hourly re-run.
