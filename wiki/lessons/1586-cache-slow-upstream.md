# Lesson: a slow upstream read should fall back to a short-lived cache, not fail the tick (#1586)
Topics: router

A GitHub rate limit made `board cards-json` time out, the tick exited rc 1 and every worker showed "error" idle (about 23 min in 3 h). Cache the last good reply and reuse it for at most 10 min; past that, skip with one line.
- Gotcha: a test `reset` must also clear the cache, or tests leak state into each other.
- Keep unreadable (non-timeout) output a failed step: only fetch failures fall back.
