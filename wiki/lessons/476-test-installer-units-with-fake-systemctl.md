# Lesson: test the unit half of an installer with a fake systemctl (#476)

The installer test only ran with `SKIP_UNITS=1`, so the three unit lists and the removal list (the plan's named gotcha: add a unit to one list and forget another) had no test. A fake `systemctl` on PATH that logs its arguments, plus a fake HOME, lets install and undo run for real with no user session.

Check: delete the new name from the removal list; `tests/test_install_units.sh` fails tests 9 and 10.
