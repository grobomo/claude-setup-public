# Lesson: a "wait until the outbox is empty" gate must wait only on the posts the reader needs, or the system's own notes stall it (#3812)
Topics: workers board-and-github

- Wrong: route-start --split waited on any unsent outbox row for the card (#2497), so the router's own `[L4 router]` notes held splits back; the split needs only the Plan post.
- Rule: filter a wait gate to the rows that matter (here: skip bodies starting `[L4 router]`), and test both sides: a skipped row starts, a needed row (`[L4 claude] Plan:`) still waits.
- Scope: only the split skips them; a normal start still waits on every row (tests/test_route_start_outbox.sh O9).
