# Lesson: a daily job that writes through master-log needs its own repeat guard (#3123)
Topics: pain
master-log dedupes only inside its repeat window and a stub or a rotated log forgets. The job keeps a per-day stamp file and also scans the log for today's line, so a lost stamp still cannot add a second line.
