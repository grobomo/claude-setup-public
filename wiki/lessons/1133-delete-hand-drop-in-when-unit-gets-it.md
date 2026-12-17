# Lesson: when a setting moves into the repo unit, delete the hand drop-in in the same step (#1133)

On 2026-12-17 the manager turned on watchdog escalation with a hand-made user drop-in (`office-watchdog.service.d/escalate.conf`), then put the same line into the repo unit file (decision 0107). The drop-in stayed. The hourly `unit-drift` health check failed ("drop-in: escalate.conf") and reopened #1133, which was about something else. Nothing broke; the alarm was noise that cost a manager turn.

- A drop-in is a temporary bridge. The PR that moves the setting into the repo unit lists "remove drop-in X" in its live steps.
- After the deploy, remove it, `systemctl --user daemon-reload`, and log it in the server changelog.

Check: `bash modules/monitoring/health-checks/checks/check-unit-drift.sh` says "no drop-ins", and `systemctl --user show UNIT -p Environment` still lists the setting.
