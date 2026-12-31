# Lesson: keep a mutation backup in a fresh mktemp -d, never a fixed /tmp name (#2399)
Topics: testing shell-and-scripts

While testing #2399 I ran `cp tool /tmp/ra.bak`, mutated the tool, then `cp /tmp/ra.bak tool` to restore. On this shared host `/tmp/ra.bak` already existed and belonged to another user, so the first `cp` failed with "Permission denied" and the restore copied that stranger's file over my tool. Every test then failed with a bash syntax error.

- Rule: put the backup in `B=$(mktemp -d)`. It is always new and only yours.
- Or skip the backup and restore with `git checkout FILE` (that is how I recovered).
- Chain with `&&`, so a failed backup stops the mutation before it starts.
