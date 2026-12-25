# Lesson: replace a per-row lookup query with one sorted read plus bisect, and keep the read lazy so old schemas still work (#3039)
Topics: testing

- What happened: `from_secretary_db` ran one `SELECT MIN(created)` per sent ask; `items.issue` has no index, so each one scanned the table. On a 13k-ask, 30k-item fake db: 22 s before, 0.34 s after, same events in the same order.
- Fix: read `(issue, repo, created)` once, sorted by SQLite, and find "first item after the ask" with `bisect_right` (strictly greater, like `created > ?`).
- Gotcha: my first version read items up front and broke a test whose old-schema db has no `items.issue`. The old query only ran when an ask existed, so the new read must also run only on the first ask.
- Test pattern: keep the old query inside the test as the reference, and count SELECTs with `sqlite3` `set_trace_callback` so a per-row query coming back fails the test.
