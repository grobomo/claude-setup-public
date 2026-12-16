# Lesson: a failed job must stamp its try, not only its success (#841)

wake-idle-claude.sh ran board lint once a day and wrote a day stamp only when lint succeeded. When lint failed or timed out, there was no stamp, so the next tick (every minute) tried again: 3.9 GitHub calls a minute, which made the load that caused the failure worse. Rule: every attempt writes a "try" stamp before it runs, and after a failure the next try waits a backoff (LINT_RETRY_MIN, 60 min). The success stamp still decides "done for today".

Check: `modules/claude/continuous-work/tests/test_wake_idle_claude.sh` has a failing fake lint; a second tick inside the backoff makes no lint call. Related: [588](588-never-retry-code-needs-one-retry.md).
