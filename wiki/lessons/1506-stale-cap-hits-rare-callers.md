# Lesson: a "too old, wait for a fresh read" cap in a stale-while-revalidate cache punishes exactly the rare callers, so serve any copy and refresh behind it (#1506)
Topics: comms-app

- What happened: the app list cache served copies up to 5 min old at once, but an older copy made the request wait for the GitHub read. A page opened after a quiet spell (the snap-live-app check every 30 min, the user opening the phone in the morning) always hit the slow path: 35-45 s with an empty board, while warm loads took 0.4 s.
- Rule: in a cache for a page that polls, any copy plus a background refresh beats a wait; the next poll shows the new data. Keep a wait only for an explicit "fresh" ask.
- Check: a test that ages the copy far past every limit (hours) and asserts the answer comes back at once.
