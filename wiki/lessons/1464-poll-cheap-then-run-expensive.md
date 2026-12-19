# Lesson: to react fast to an event without a push, poll a cheap local signal often and run the expensive step only when it fires (#1464)
Topics: workers deploy-and-services

The router needs GitHub calls, so running it every minute would burn the rate limit. Its "a run ended" signal is local and free: a routes.db row says `running` and /proc has no process with that pid and start time. A 1-minute timer checks only that, then runs the router once. Two guards keep it cheap and safe: the router's own flock (a second pass exits quietly, so it never overlaps the wake run), and a stamp so the same ended run that the router could not clear does not start a pass every minute.

Reuse the existing test of "ended" (the router's `alive()`, loaded from its file) instead of writing a second one that can drift.
