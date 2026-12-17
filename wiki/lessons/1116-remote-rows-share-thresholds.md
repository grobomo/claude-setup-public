# Lesson: a remote check must reuse the local thresholds and the router's ssh(), or it drifts (#1116)

Remote rows of the office watchdog first had their own ssh call and only a crashed check (#471). Going through the router's `ssh()` gives one place for ssh options and the HostDown rule, and reading the same `ALARM_*_MIN` env keeps remote and local alarms agreeing. Test data: a route row with `started` far in the past made every remote test HUNG, so fake rows need a recent start.
Check: bash modules/claude/office-watchdog/tests/test_check_office.sh
