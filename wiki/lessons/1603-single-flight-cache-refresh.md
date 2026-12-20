# Lesson: a TTL cache needs a lock, or every caller refetches at expiry (#1603)
Topics: board-and-github shell-and-scripts

A 30 s copy only saves calls if one caller refreshes it. Without a lock, every caller that sees the expired copy fetches at once (113 cards-json calls in 10 min instead of 20).

- Take flock on a lock file, then read the copy again inside the lock: it may be fresh now.
- If the wait times out, serve the stale copy rather than fail.
- Gotcha: a reader that used to wait for its own fetch now joins one already running, so a test that timed that wait must allow it.
