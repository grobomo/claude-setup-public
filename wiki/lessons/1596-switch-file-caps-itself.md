# Lesson: a time-limited off switch must cap its own end, not trust the value in the file (#1596)
Topics: continuous-work

A manager-off flag holds an end time, but whoever writes the file could write a far-future number and switch the manager off for good. claude-wake therefore clamps the end to the file's mtime + 4 h and treats an unreadable file as ended, so every failure mode turns the manager back on.

Check: tests M1-M6 in modules/claude/continuous-work/tests/test_wake_idle_claude.sh.
