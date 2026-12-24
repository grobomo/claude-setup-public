# Lesson: a bulk-close tool defaults to a dry run and skips what has a key (#2677)
Topics: hub

Make the destructive flag opt-in (--apply), and make the test prove idempotence: a second --apply closes zero. Mutate the skip rule (the fingerprint check) to show the test guards the safe path.
