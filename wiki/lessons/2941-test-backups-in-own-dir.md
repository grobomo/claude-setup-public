# Lesson: keep mutation-test backups inside your own clone, never at a fixed /tmp name (#2941)
Topics: testing

On a shared host, other workers use /tmp too. A mutation proof did `cp FILE /tmp/m.bak`, the copy failed (another user owned that name), and the restore step `cp /tmp/m.bak FILE` then copied the other user's file over the code. Fix: back up to a path only you own (`.git/NAME.bak` in the clone, or `mktemp`) and use `set -e` or `&&` so a failed backup stops the mutation. Check: `git diff --stat` after the restore shows only your intended lines.
