# Lesson: a failed backup copy is not a backup (#412)

While mutating a file to prove a test catches it, `cp f /tmp/x.bak` failed (a stale file owned by another user was there) and the shell went on. Restoring from that path would have pasted a foreign file over the tool.

Check: back up with `git stash` or a `mktemp` name, chain steps with `&&`, and confirm the restore with `git diff`.
