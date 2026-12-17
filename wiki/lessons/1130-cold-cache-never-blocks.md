# Lesson: a cache with no copy yet must answer "warming", not make a request wait (#1130)

Stale-while-revalidate only helps once a copy exists. The first request after a restart hit the cold path (26 s) and every parallel caller queued behind the lock.
- Fill caches in a startup thread; a cold request returns empty data plus a "warming" flag (X-Warming header for arrays) and the page re-polls.
- Never cache or show the empty warming reply: it would overwrite the good copy in localStorage.
- A first-read failure must not leave a half-filled cache (t without d): keep the error and a retry-not-before time instead.
