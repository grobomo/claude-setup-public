# Lesson: a repair action should name the one state it acts in (#530)

`restart-unit` acts on `failed` or `inactive` units. A hung app is `active` to systemd while its port is dead, so a second action, `restart-app`, acts only on `active`. Each action owns one state, so they never both fire on one unit, and "active but failing" is the only case where a restart can break a unit systemd is already handling.

- Test the states the action must ignore (failed, inactive, activating), not only the one it acts on.
- Count the cap per action: an app restart loses state, so it gets 3 per 24 h, not 3 per hour.
- Read config for a check (port) with grep from the env file, never `source`: a bad value then cannot run code.

Check: `sh modules/monitoring/health-checks/tests/test_run_health_checks.sh`, tests 24-28.
