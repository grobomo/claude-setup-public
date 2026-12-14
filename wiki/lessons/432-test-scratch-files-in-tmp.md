# Lesson: never use a fixed name in /tmp for a backup in a mutation run (#432)

While running mutation tests I saved a backup of a tool as `/tmp/ra.bak`. The copy failed with "Permission denied": another user's file with that name already existed. My restore line `cp /tmp/ra.bak tools/route-act` still worked (it was readable), so it overwrote my tool with the other user's old file, and the next test run used the wrong code. `git diff --stat` showed 455 changed lines in a file I had changed by 25, which gave it away.

Rule: use `mktemp -d` for scratch copies, and run mutations from git (`git checkout FILE` restores a tracked file) rather than from a hand-made backup. Never let a restore run if the save step failed.

Check: after each mutation round, `git diff --stat` must show the same sizes as before.
