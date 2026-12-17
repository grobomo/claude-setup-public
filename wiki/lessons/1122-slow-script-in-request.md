# Lesson: never run a slow script inside a request; serve the old copy and refresh in one background thread (#1122)

- A 22 s script run under a lock in a request made every other request queue (and starved the 2 CPUs).
- Pattern: stale-while-revalidate with a "busy" flag (as #920); only the first call with no copy may wait.
- Gotcha: a TTL counted from the END of a slow run means near-constant re-runs; use a long TTL.
- Gotcha: a cold fetch hidden inside a "cheap" helper (queued_not_worker_ok) slows unrelated pages; give such helpers a cached-only mode.
