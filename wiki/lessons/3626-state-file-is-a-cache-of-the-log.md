# Lesson: a state file is a cache; re-read the log tail under the lock (#3626)
Topics: shell-and-scripts testing

A writer stopped between the append and the state save leaves the state one line behind, so the next add repeats a seq. Trust the append-only log, not the side file, and fall back to the state only when the tail is unreadable.
