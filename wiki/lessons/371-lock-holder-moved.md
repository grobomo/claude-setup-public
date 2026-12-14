# Lesson: when you move who holds a lock, grep for every check of who holds it (#371)

#306 changed the `cl` launcher so it keeps the one-Claude lock itself and starts Claude without the lock fd (`9>&-`). That fixed a stuck lock, but `restart-claude-work.sh` still asked "does the calling Claude hold the lock?". The answer was now always no, so every planned restart was refused (exit 3). Nothing failed loudly: the refusal is a designed safety path, and the restart tests still passed because their fake Claude took the lock itself, the old shape.

Fix: accept the lock when the Claude or its direct parent (the wrapper) holds it; still never a further ancestor, so the 2026-12-07 "wrong session ended" guard stays. A test now builds the real shape (wrapper holds lock -> Claude without it).

Check: after changing which process holds a resource, `grep -rn` for the lock path and for holder checks (`/proc/*/fd`, `flock -n`), and make each test's fake match the new process tree.
