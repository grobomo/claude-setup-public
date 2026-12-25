# Lesson: a hash chain needs a tail check too, since editing the last line breaks no later link (#2907)
Topics: security shell-and-scripts

Each line's `prev` proves the line before it is unchanged, so an edit to line K shows up at line K+1. The newest line has no successor, so `master-log verify` also compares it with the hash kept in the state file. Keeping that hash in the state (written under the same lock) also makes rotation free: the first line of the new file just uses it. If the state is lost, the writer re-hashes the file tail.
