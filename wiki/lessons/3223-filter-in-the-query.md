# Lesson: filter items by kind in the SQL, so skipped ones cost no task or draft (#3223)
Topics: testing

A kind check in read_items (WHERE kind IN ...) keeps p0 and alert items out of every later step at once. Tie the allowed list to its source (ingest KINDS) with a test, so the two cannot drift.
