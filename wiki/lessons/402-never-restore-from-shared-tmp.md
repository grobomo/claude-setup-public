# Lesson: never keep a backup in a shared /tmp name (#402)

While running a mutation test I saved the file with `cp f /tmp/s.bak`, then restored with `cp /tmp/s.bak f`. The first cp failed (an old /tmp/s.bak owned by someone else, permission denied), the second succeeded and overwrote my work with that stranger's old copy. Git caught it (diff showed 298 deleted lines).

Rule: commit or `git stash` before a mutation and restore with `git checkout FILE`; or use `mktemp`. Never chain a restore after a backup that may have failed.

Check: `git diff --stat` after every restore; it must show only your change.
