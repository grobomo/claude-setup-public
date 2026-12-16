# Lesson: a cleanup glob follows a symlinked parent dir, so check every level (#720)

The scratch cleaner deletes `BASE/*/SESSION-UUID` dirs. It skipped a symlinked SESSION dir, but a test with a symlinked PROJECT dir (`BASE/link -> elsewhere`) showed `glob("BASE/*/*")` walks through the link: the cleaner deleted a dir outside BASE. `os.path.islink(p)` only checks the last part of the path.

Rule: for any delete-by-pattern, check that no level is a symlink AND that `realpath` of the target sits where you expect (here: two levels under `realpath(BASE)`). Write the test with a symlink at each level, not just the leaf.

Check: `sh modules/monitoring/disk-monitor/tests/test_disk_monitor.sh` has "never follows symlinks"; removing both guards (a mutation) makes it fail.
