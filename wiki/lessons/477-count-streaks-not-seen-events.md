# Lesson: count streaks, not "seen" log lines (#477)

A log that records "seen" on every run is not a count of alarms. Count streaks (first seen to fixed), or one 40 min problem scores 40 alarms.

Check: feed the counter one long problem (many lines, one cause) and expect 1.
