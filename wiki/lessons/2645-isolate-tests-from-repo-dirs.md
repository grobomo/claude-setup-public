# Lesson: a tool that reads a repo dir by default needs an env override, and old tests must set it to an empty dir (#2645)
Topics: testing

When list-scheduled-jobs.py started reading modules/clock lanes from the repo, its old fake-systemctl tests broke: they suddenly saw 30 real jobs. Give every new input path an env override (CLOCK_DIR here) and point existing tests at an empty dir, so a new data source never changes their counts.
