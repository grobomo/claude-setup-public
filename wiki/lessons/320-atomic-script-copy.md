# Lesson: replace a script that may be running with rename, never cp over it (#320)

Syncing the live tree, I copied a new `wake-idle-claude.sh` over the old one with `cp` while the wake timer was running it. Bash reads a script a few bytes at a time as it runs, so it read the rest from the new file at the old offset and ran the fragment `meout` (from `timeout`): "command not found", rc 127, one sweep lost. `cp` rewrites the same inode; `mv` (rename) swaps in a new inode, and the running bash keeps reading the old one.

Fix: copy to a temp file in the same directory, then `mv` it over the target (`install` does the same). Check: `grep 'command not found' LOG` after a sync shows nothing; `ls -i FILE` shows a new inode number after the copy.
