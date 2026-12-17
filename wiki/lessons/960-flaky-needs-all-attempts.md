# Lesson: a flaky CI job only shows when you read every attempt, not the run's last result (#960)

A rerun replaces the run's conclusion with the new attempt's, so a job
that failed once and passed on rerun looks green in `gh run list`. The jobs
API with `filter=all` returns every attempt. Flaky = the same head sha has
both a passed and a failed attempt of the job.

Check: tests/test_report_ci_health.sh (fixture runs 1 and 2 have a failed
and a passed attempt of the same sha).
