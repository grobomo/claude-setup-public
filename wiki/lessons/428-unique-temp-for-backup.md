# Lesson: back up with mktemp, never a fixed /tmp name (#428)

**Lesson:** a mutation test needs a backup of the file. I used `cp f /tmp/x.bak`; that name already existed (another user's, so the cp failed) and the later restore copied THEIR stale file over mine. Use `M=$(mktemp)`, or `git checkout FILE` to restore. Check the cp succeeded before mutating.

**Lesson:** when a tag format changes, grep every reader (board, comms-app, ask_rules), not only the writer, or the new comments look like the user's.
