# Lesson: a hand-added systemd unit must also go in the unit path audit list (#780)

The hourly label timer was a new unit file. The PATH audit test (test_unit_path_audit.sh) reads a marker line in each unit (was a list, #2174), so a unit added by hand without one fails; before that it escaped the audit. A test that ends its check with `|| true` hides real failures: take the exit code and ignore only the known warnings.

Check: `grep label-issue-types modules/claude/daily-reflection/tests/test_unit_path_audit.sh`, and `sh tests/test_label_timer.sh`.
