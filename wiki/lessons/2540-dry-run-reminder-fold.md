# Lesson: a daily job that needs gh login goes in user-jobs.d with an "at" manifest (#2540)
Topics: deploy-and-services testing

Folding a timer into the clock: pick the dir by account (gh login means modules/clock/user-jobs.d, not jobs.d) and the schedule by intent (`at` for "once a day", not `every: 96`, which drifts with restarts). Test the job by copying it into a temp tree with a fake `tools/dry-run-reminder`, so the test sees the call without touching real cards.

Check: `bash tests/test_clock_job_dry_run_reminder.sh`.
