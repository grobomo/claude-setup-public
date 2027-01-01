# Lesson: a timer that drains a big backlog needs a cap, a time budget and an age limit (#4864)
Topics: planner

- A job that starts after a long outage faces the whole backlog. Without bounds its first run is slow (one lookup per key) and floods the target with stale items.
- Read the target once, not per item; keep the per-item check only right before a write.
- Bound each run by count and by time, newest first, and count what is skipped so a human or agent sees the rest.
- **Lesson:** a launcher in the 1-min clock lane must return in 10 s: start the real work as a transient unit with `start-detached-job` and `flock -n`.
