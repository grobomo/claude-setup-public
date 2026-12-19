# Lesson: a loop that spawns one process per row should become one batch call (#1530)
Topics: workers shell-and-scripts

The router tick spent 133 s in check calling route-prs once per review row (57 x 2.3 s): each call paid process start, list reads and 3 REST reads. Fix: `route-prs --batch` reads "WORKER CARD" lines, does the list reads once and the per-PR REST reads in 8 threads, and the router prefetches once per tick.

- Keep the single-row path; test that every batch row equals the single answer (the contract that keeps both honest).
- Batch failure must fall back to single calls, never skip rows.
- The slow part was the per-row REST reads, not the cached list: measure, then thread what is I/O bound.
