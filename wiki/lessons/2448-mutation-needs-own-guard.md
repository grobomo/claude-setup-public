# Lesson: a mutation that drops a guard can survive when a lower layer guards the same thing, so test the guard where only it acts (#2448)
Topics: testing git

Dropping the `git status --porcelain` check in clean-own-tmp.sh did not delete the dirty worktree: `git worktree remove` without --force refuses untracked files on its own. The real run looked fine; only the dry run (which never calls git remove) showed the mutant listing the dirty worktree. Check: assert on the `--dry-run` list, where the script's own guard is the only one.
