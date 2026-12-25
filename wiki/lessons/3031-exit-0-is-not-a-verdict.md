# Lesson: an exit 0 that was never judged needs its own signal (#3031)
Topics: claims

When a gate can pass without its main check running, say so on a side channel (a stderr line) and let callers that cache verdicts skip the cache. Gotcha: the exit code must stay 0 so existing callers do not break.
