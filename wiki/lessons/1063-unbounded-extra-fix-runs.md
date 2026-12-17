# Lesson: a cap with an "one more run per review" exception is no cap; a PR that cannot be tested before push loops for hours (#1063)

PR #674 (a CSS layout change) got about 12 fix rounds in 8 h because workers have no browser (#694), so CI was the only test, and each manager review started one more run past MAX_FIXES. The scorecard line "oldest open worker PR waits 9.6 h" was correct; the cause was the loop, not the timer. See wiki/rca/0029-worker-pr-open-9h.md.

Check: when a PR passes 3 fix rounds on the same kind of failure, stop and ask whether the worker can test it before pushing; if not, the manager takes it over.
