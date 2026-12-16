# Lesson: a hand-added systemd unit must also go in the unit path audit list (#780)

The hourly label timer was a new unit file. The PATH audit test (test_unit_path_audit.sh) keeps its own list of units, so a unit added by hand and not listed there escapes the audit. A test that ends its check with `|| true` hides real failures: take the exit code and ignore only the known warnings.

Check: `grep label-issue-types modules/claude/daily-reflection/tests/test_unit_path_audit.sh`, and `sh tests/test_label_timer.sh`.
