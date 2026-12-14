# Lesson: a test fake that ends with `exit 0` hides every failure you wanted to simulate (#345)

The fake `systemctl` for tests/test_deploy_main.sh answered `is-active` with a `case` whose last command was a `[ -e file ]`, then a trailing `exit 0`. The `exit 0` overrode the test result, so "stopped service" always looked active and the test for "not restarted" failed for a reason that looked like a bug in the tool. Second gotcha: a helper used inside a rollback path (`restart_services` reading `$svcs`) was called before the variable was set; with `set -u` the tool died silently instead of rolling back. Set such variables to empty at the top.

Check: for each fake, add one check where it must say "no" and watch it fail the tool. Then mutate the tool (delete the line you added) and confirm a test goes red.
