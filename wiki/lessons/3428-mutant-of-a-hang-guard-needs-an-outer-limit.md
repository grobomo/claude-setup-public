# Lesson: a test for a hang guard needs its own outer time limit, or the mutant that drops the guard hangs the test instead of failing it (#3428)
Topics: testing

The frozen-clock case in tests/live/deadman-real-alert-dry-run.sh checks that DM_WALL_MAX_S stops the poll loops. The first mutation run (wall-clock check removed) did not print CAUGHT: the case span forever and run-mutation hit its 270 s limit, and the stopped run left three processes spinning.

- Wrap the guarded case in a shorter outer limit (here `timeout -s TERM 40`), so a missing guard is a quick FAIL with a clear line.
- The same goes for a "TERM leaves nothing behind" case: poll for the exit with a cap, then KILL leftovers, so a broken cleanup does not leave orphans on a shared host.
- After stopping a hung test run, look for and kill its children (`pgrep -af NAME`).
