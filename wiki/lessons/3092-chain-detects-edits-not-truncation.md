# Lesson: a hash chain detects edits to earlier lines, not deleting the last line (#3092)
Topics: pain

Each line holds the hash of the line before, so changing line N breaks line N+1. Dropping the tail leaves a valid chain. To catch that, store the latest hash somewhere else (a later step).
