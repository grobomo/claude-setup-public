# Lesson: a per-tick report needs a seen-set in the DB, not in memory (#1570)
Topics: router

The router is a new process each tick, so a Python set forgets. Keep "already reported" keys in sqlite, include the start time in the key (pid reuse), and drop keys of ended processes so the table stays small.
