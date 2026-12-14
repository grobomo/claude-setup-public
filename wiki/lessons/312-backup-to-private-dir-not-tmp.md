# Lesson: back up a file with mktemp -d, never a fixed /tmp name (#312)

While running a mutation test I did `cp file /tmp/r.bak`. The name already existed, owned by another user, so the backup failed. My later "restore" `cp /tmp/r.bak file` then copied THAT user's old file over the router script (648 lines lost; git restored it). /tmp is shared: fixed names collide.

Check: use `M=$(mktemp -d)` for backups, or `git checkout FILE` to restore, and run `git diff --stat` right after restoring.
