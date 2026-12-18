# Lesson: warn, never block, on a cheap duplicate check (#1379)

A guard that only prints to stderr and fails silent (5 s timeout) costs nothing when the network is down, yet stops a duplicate PR. Test with a fake `gh` on PATH so the real one is never called.

Topics: shell-and-scripts board-and-github
