# Lesson: end an idle session instead of waking it, and put the sleep marker where the restart watchdog looks (#1087)

A watchdog that restarts Claude every 5 minutes would undo any "end the idle session" step, so the sleep marker (STATE_DIR/asleep) has to be checked by start-claude-work.sh too. Reuse the existing no-AI timer's wake conditions (one function) for both "wake an idle session" and "wake a sleeping one", so the two cannot drift.

Check: tests/test_wake_idle_claude.sh Z1-Z6 and tests/test_start_claude_work.sh AS1-AS2.
