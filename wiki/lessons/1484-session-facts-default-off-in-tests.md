# Lesson: a new SessionStart fact that calls a slow tool must default to off in the hook tests (#1484)
Topics: testing shell-and-scripts

The fleet busy line runs measure-worker-busy (ssh reads, up to 20 s). The 180 existing hook tests call show-session-facts.sh with a fake PROJECT_DIR; without `BUSY_CMD=` in the test header they would each try the real tool. Same pattern as PACE_CMD and MEMHOGS_CMD: env var with an empty value turns the fact off, one test sets a fake. Cache only successful answers (10 min), so an outage is retried at the next session, and print "unreadable (reason)", never 0.

Check: `bash modules/claude/continuous-work/tests/test_work_hooks.sh` (tests 25m-25r).
