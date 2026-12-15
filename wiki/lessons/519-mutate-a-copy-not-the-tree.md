# Lesson: run mutation checks on a temp copy, never the real tree (#519)

A worker mutated a file in place and restored it with `git checkout -- FILE`. The file also held an uncommitted feature, which the restore deleted (#515). Hand-made `/tmp/x.bak` backups had clashed the same way before.

Fix: `tools/run-mutation FILE OLD NEW -- TEST_CMD...` copies tracked and untracked files (current content) to a `mktemp -d`, replaces exactly one OLD (0 or 2+ matches: rc 2, nothing run), runs the tests there, and removes the copy on exit, failure or kill. Plan the check so the tool cannot hurt: the only way to damage the real tree is a bug in the tool, so test that with a checksum before/after, and mutate the tool itself with the tool.

Gotchas: a bash `trap` waits for a foreground command, so run the test command in the background and `wait` (wait is interrupted by the trap). Test fixtures: an OLD string that is a prefix of another line matches twice.

Check: `bash tests/test_run_mutation.sh`.
