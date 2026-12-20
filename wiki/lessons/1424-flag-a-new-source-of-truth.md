# Lesson: add a new source of truth behind a default-off flag, and fail safe to the old one (#1424)
Topics: board-and-github testing

ASSIGNMENT_SOURCE=routes makes `board sync-now` keep a card in Now while routes.db has a running row (S2 of decision 0124). Default stays tasklines, so rollback is an env flip.

- A missing or unreadable routes.db returns no rows, so the task lines still decide and Now is never emptied by a broken db.
- Test the crash window directly: a running row with no task line is what a router killed after route-start looks like; the next sync-now must repair Now.
- Mutate the flag check: with it wrong, 3 tests fail.
