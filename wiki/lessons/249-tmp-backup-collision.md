# Lesson: never use a fixed name in /tmp for a backup: other workers share it (#249)

For a mutation test I backed up my script with `cp script /tmp/inst.bak`, broke the script, ran the tests, and "restored" with `cp /tmp/inst.bak script`. Another worker (a different Unix user) had already left a `/tmp/inst.bak`. My `cp` to it failed (the sticky bit on /tmp stops you from replacing another user's file), but the commands ran on, so the "restore" copied THEIR file over mine, and the next mutation runs executed a stranger's script. It happened to be harmless (it stopped on its first line), and `cmp` said "restored" because it compared the file with the same foreign copy.

Rule: backups and scratch files go in `W=$(mktemp -d)` (unique, mode 700), chain the steps with `&&` so a failed backup stops the run, and check the restore against something you know (the first lines, or a sha256 taken BEFORE the mutation), not against the backup itself.

Check: `ls -l /tmp/*.bak` shows files owned by other users on a shared server; `mktemp -d` prints a new path each time.
