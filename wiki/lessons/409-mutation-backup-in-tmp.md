# Lesson: back up before a mutation, and do not chain the restore (#409)

When mutating a file for a test, `cp f /tmp/x && sed ...; cp /tmp/x f` is unsafe: if the first cp fails (a stale file I do not own at that path), the restore still runs and overwrites the file with the stale copy.

**Lesson:** make the backup in `mktemp -d`, and check `git diff --stat` after. `git checkout FILE` is the safe restore when the file was clean before.
