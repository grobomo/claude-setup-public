# Lesson: match a sibling by its counter token, not by title similarity (#1354)

Topics: board, lint, tests

A duplicate check on near-equal titles flags planned steps ("phase 4" / "phase 5"). Compare the counter tokens (phase X, batch N of M) and treat differing tokens as siblings. Keep a test that identical titles are still a pair, so the rule cannot hide real duplicates.
