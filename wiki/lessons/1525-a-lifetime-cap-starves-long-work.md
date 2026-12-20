# Lesson: a safety cap on "runs ever" starves long work; cap runs per time window and say when it blocks (#1525)
Topics: workers

A lifetime count (`SELECT count(*) ... WHERE key=?`) stops runaways but also stops all help once a long job used its budget early. Add `AND started > now - window` so the budget refills, and queue one notice per window when the cap blocks, so the stop is never silent.
