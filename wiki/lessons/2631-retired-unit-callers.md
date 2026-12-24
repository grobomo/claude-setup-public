# Lesson: when a unit is retired, grep for every caller that starts it by name, not just the timer that ran it (#2631)
Topics: deploy-and-services testing

#2618 removed clean-claude-scratch.service and moved the job into cleanups, but check-disk-usage.py still ran `systemctl --user start clean-claude-scratch.service` at 90% disk, so the emergency cleanup failed every time, only when it mattered most. Tests had replaced the command with a fake (DISK_CLEAN_CMD), so the default was never exercised.

How to apply: when retiring a unit, `git grep UNITNAME` across code, not only unit files. Give each overridable default at least one test that runs with the override unset (here: DISK_CLEAN_ARGS appends test paths to the real default command).
