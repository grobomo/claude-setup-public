# Lesson: a shared jsonl log carries rows of several kinds, so every reader filters by kind (#815)

router-history.jsonl holds "workers" rows, admission-shadow rows, memory-pressure rows (with avail_mb) and now oom-kill rows. A reader that assumes one shape breaks when a new kind lands. The #815 report needed the free-MB value from a different row kind than the hold it explains, joined by time (newest memory-pressure row within 120 s).

Check: every reader of the file uses `row.get("kind")` or isinstance guards; a test feeds it one row of every kind.
