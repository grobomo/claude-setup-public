# Lesson: never restore a backup from a fixed /tmp name (#363)

I backed up a file with `cp f /tmp/m.bak`, which failed (another user owned that name). My restore `cp /tmp/m.bak f` then succeeded and overwrote my file with a stranger's 3600-line file. `git diff --stat` caught it. Use `mktemp -d` for backups, or just `git checkout` / `git stash`, and chain with `&&` so a failed backup stops the run.

Check: `git diff --stat` after every mutation experiment; the numbers should match what you meant to change.
