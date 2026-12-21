# Lesson: a back-off must end on every event that changes the answer (#1927)
Topics: workers testing

The empty-split back-off (#1745) waited 60 min unless the Plan comment changed. But a merged p0-of-N PR also changes the answer (the next step unlocks), so workers sat in p0-standby for up to an hour while the split would have found cards.

Pattern: when a back-off stores "what I saw", store every input whose change could change the result (here: the open p0-of-N cards in Queued/Now, in split-empty.json), and end the wait when one of them changes. Add a floor (15 min, ROUTE_SPLIT_FLOOR_S) so a busy main does not retrigger every tick.

Second gotcha: a verb that only works locally (split) silently did nothing when every candidate was remote. A read-only job can run under any local worker.

Check: tests/test_route_split_backoff.sh, checks D0-D3 and E1.
