# Lesson: a hook that gates on another tool's alarm should read that tool's saved state (key + shown time), not re-run it or parse its printed text (#3535)
Topics: shell-and-scripts workers

worker-alarm keeps STATE_DIR/worker-alarm.json with a "seen" map: key -> {first, shown}. A key with shown > 0 was printed by `check` and is dropped once the alarm clears, so "shown > 0" means "due now" without running the alarm (slow, gh calls) inside a PreToolUse hook. The key also gives the start time (first) that the release rule compares against. Fail open when the file is unreadable: the alarm is a signal, not a lock.
