# Lesson: a cache TTL must be at least as long as the job that reads it, or most reads miss (#1350)
Topics: board-and-github workers

route-prs cached its `gh pr list` replies for 20 s (#836). The router asks it once per route row and per worker, but one tick runs 3-10 min, so asks were spread far apart and most missed: 12.6 s cold vs 1.7 s warm on this host.

The fix was not a longer global TTL (other callers want fresh data) but a TTL tied to the caller: the router passes "seconds since this tick began + 20", so one snapshot serves the whole tick.

Check: count the calls and the seconds per command (the router's `timing: cmd` lines) before choosing what to cache.
