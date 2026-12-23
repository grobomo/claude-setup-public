# Lesson: after folding a timer into a shared one, delete its old unit files too, or tests keep checking a file nothing installs (#2540)
Topics: deploy-and-services testing

#1948 moved the hourly usage job into weekly-report.timer, but `claude-usage-report.service` and `.timer` stayed in the repo. Two tests still read the old service's `ExecStart=`, so they passed while proving nothing about the job that really runs.

Rule: a fold PR removes the old units in the same change, points the tests at the new owner's job line, and adds one test that runs the real installer (fake HOME, fake systemctl) and checks the old unit is gone.
