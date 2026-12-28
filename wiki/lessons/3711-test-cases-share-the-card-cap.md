# Lesson: new cases at the end of a router test share its hourly card cap with the cases before them, so set the cap high for them or they silently file nothing (#3711)
Topics: workers testing

Added split cases to tests/test_route_split_filed_map.sh failed with an empty note. The run log said "split #9: card cap reached (6 per 3600s); wait": the earlier cases had already filed 6 cards in the same fake hour. Fix: run the new cases with ROUTE_CARD_CAP=50.

How to apply: when a router test case gets no output, read "$T/run.log" first; a cap or backoff line there explains most empty results.
