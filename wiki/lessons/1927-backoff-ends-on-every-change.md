# Lesson: a back-off must end on every event that changes the answer (#1927)
Topics: workers testing
<!-- Index: Back-off ends on every event that changes the answer (#1927) || split back-off, floor -->

The #1745 back-off for an empty P0 split ended only on a new Plan comment or after 60 min. But a merged p0-of-N PR also unlocks next steps, so workers sat in p0-standby for up to an hour.

- Store what the answer depends on next to the timer (split-empty.json "sig": the open Queued/Now p0-of-N cards) and compare it each tick.
- Keep a floor (15 min, ROUTE_SPLIT_FLOOR_S) so a busy main does not retrigger every tick.
- **Lesson:** a timer alone is a guess; list the events that change the answer and end the wait on each.
- Same card: a split needs a worker with a launcher, not a standby one. Remote workers have no split verb, so a free local worker runs it (the cards go to any worker).
- Test it with a stub object for the exact method when the end-to-end setup cannot isolate the case (remote status needs ssh).
