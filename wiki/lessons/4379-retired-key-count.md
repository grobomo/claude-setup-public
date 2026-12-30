# Lesson: an alarm must count what is still wrong, not what once went wrong (#4379)
Topics: worker-alarm planner

RETIRED-KEY counted every retired row of 48 h (90), but keys that got a card, were built or named on main were already handled (37 left). Subtract each "handled" signal from the count: a stale alarm teaches people to ignore it.
**Lesson:** when an alarm reads an append-only log, filter it against current state before it counts.
