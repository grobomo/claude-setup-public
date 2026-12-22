# Lesson: set a "retried" flag only when the retry really started, or a load-gated retry is lost for good (#2218)
Topics: router testing

The #2048 sweep set `retried` before `start_review`, which refuses on a busy host; the row then never retried. Record the attempt only on success, and cap retries per run so a backlog (32 dead rows) does not start at once.
