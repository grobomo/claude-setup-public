# Lesson: restore a mutation from a private temp dir, not a fixed /tmp name (#413)

I backed up a file to /tmp/NAME.bak, mutated it, then restored it. The backup cp failed (a stale file from another user owned that name), but the restore cp still ran and copied the stale file over my work. The tests then failed, which is how I noticed.

Rule: `T=$(mktemp -d)` for backups, and use `git stash` or `git diff` to confirm the tree after a restore.

Check: after restoring, run `git diff --stat` and the full test file.
