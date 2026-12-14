# Lesson: keep mutation-test backups in your own mktemp dir (#351)

I backed up the file to a fixed name in /tmp, but that name already existed and belonged to another worker, so the copy failed. My "restore" step then copied THEIR file over my work. The shell chain kept going because nothing used `set -e`.

Check: `K=$(mktemp -d)` for backups, and `cmp` the file after restoring (or `git diff --stat`) before trusting the next test run. Also print NOCHANGE when a `sed` mutation did not change the file: a mutation that changes nothing proves nothing (my M3 first "passed" that way until a test case was added).
