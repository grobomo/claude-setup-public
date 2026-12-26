# Lesson: gate on the task's own role, not a default, or "no role" slips through (#3278)
Topics: board-and-github testing
<!-- Index: Gate on the task's own role (#3278) -->

The dispatcher falls back to `--role builder` when a task has no payload role. The pair gate must read the payload role only, or a role-less task would count as a builder task and start. Adding a gate also breaks old tests that made role-less tasks: give them a role, do not loosen the gate.
