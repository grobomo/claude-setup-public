# Lesson: a received log copy can hold many sessions, so find your own chain by its first line (#3559)
Topics: testing deploy-and-services

Each session's audit chain restarts at seq 1 (prev = 64 zeros), so comparing a session with the start of a shared syslog copy fails for every session but the first. Start at the first received line equal to the session's first line, stop at the next seq-1 line, and name seq 1 when the first line is absent. A test needs a copy with 2-3 sessions plus a missing middle line.
