# Lesson: a unit list copied into a script goes stale when a timer is retired; test it against retired-units.d (#2585)
Topics: shell-and-scripts testing

The user switch UNITS default still named retired timers, so a switch failed on them. The test now reads the default and fails if a NAME.timer has a file in retired-units.d. It runs before the root/container guard so it works anywhere.

Check: `tools/run-mutation` putting claude-usage-report.timer back makes the test fail.
