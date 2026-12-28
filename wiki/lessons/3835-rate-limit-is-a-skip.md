# Lesson: a periodic follower treats an upstream rate limit as a skip, not a failure (#3835)
Topics: ingest

A rate limit clears by itself and the state file is only written at the end of a pass, so the next tick retries safely. Detect it by exit 75 or "rate limit exceeded" in stderr, print one SKIP line, exit 0. Keep other errors loud, and keep one-shot modes (catchup) failing: they have no next tick.
