# Lesson: fold a timer into the clock lane that matches its period, and keep a detached job's manifest timeout tiny so the lane budget still fits (#2633)
Topics: clock systemd

The card said user-jobs.d (15-min tick), but run-health-checks.timer fired every minute and checks.conf has 1-minute checks; user-jobs-fast.d/README.md says a job faster than 15 min goes in the fast lane. Moving it to the slow lane would have silently made 1m and 5m checks run every 15 min.

The fast lane has a 5 min budget, checked by tests/clock/test_user_jobs_budget.py (sum/4 + max). A 60 s timeout broke it (312.5 > 300 s). The job only starts a transient unit (`systemd-run --no-block`) and returns, so 10 s is honest and fits.

Skip, do not fail, when the previous pass still runs: a slow check is not a job failure, so the job exits 0 when the unit is active or the flock is held, instead of raising a clock-job-failed pain every minute.
