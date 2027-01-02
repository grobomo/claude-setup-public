# Lesson: a hook that adds context needs a rate limit, not only a dedupe (#4987)
Topics: workers deploy-and-services

Per-session dedupe stopped the same note twice, but a steady stream of new notes on most tool calls still refilled the manager's context (483 auto-recall injections in one session, card #4987). A count of calls since the last injection (at most 1 per 5) caps the stream; the moments that matter most (a task change, after a compaction) stay exempt.
