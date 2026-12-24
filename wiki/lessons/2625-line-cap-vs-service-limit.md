# Lesson: a per-job cap at or above the unit's TimeoutStartSec never fires (#2625)
Topics: deploy-and-services testing

systemd kills the whole oneshot at TimeoutStartSec, so a run-cleanups.sh
line cap (GNU timeout) of 50m under a 30min service limit is dead
config: the kill takes every later job with it. Compare the numbers in
a test that reads both files, with a named, single-line exception while
the fix (#2623) is unmerged. Mutate a different line than the exception
(check-disk-usage 5m -> 50m) to prove the test bites.

Check: tests/test_cleanups_line_caps_below_service_limit.sh.
