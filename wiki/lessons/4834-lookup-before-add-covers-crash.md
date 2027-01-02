# Lesson: an idempotent filer looks the item up on the target right before each add, so a crash between the add and the log row heals itself (#4834)
Topics: planner

A local "done" log alone is not enough: if the run dies after the card is made but before the row is written, the next run makes a twin. A lookup by a stable key on the board (title "dl-KEY:" or the body marker) right before the add catches it, and a failed lookup must stop the run (fail closed), not count as "not found".
