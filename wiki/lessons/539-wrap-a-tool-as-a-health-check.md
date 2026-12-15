# Lesson: turn a report-only tool into a timer by wrapping it in a health check (#539)

The weekly manager-role audit already existed as `tools/audit-manager-role`. Instead of a new systemd timer, a 6-line check script runs it and maps its exit codes (0 ok, 1 FAIL, 2 unreadable) to the runner's two (0, 1), adding a "board unreadable" line so the card says why. The runner already gives timeout, state, one card per failure and the timers-overdue watch, so no new unit is needed. Find the repo path relative to the script, and give the wrapper a test hook (AUDIT) plus the tool's own env (BOARD, FLAGS) so tests use fakes.

Check: `sh modules/monitoring/health-checks/tests/test_check_manager_role.sh`.
