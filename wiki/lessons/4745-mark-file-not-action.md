# Lesson: a monitor script writes a mark file; acting on it is a separate, later step (#4745)
Topics: shell-and-scripts testing
A plain script that only writes a mark plus one log row per event is easy to test by replaying a transcript, and it does not collide with cards that edit the Stop hook. **Lesson:** keep detection and action in different changes. Gotcha: transcript row formats are not a documented API, so parse defensively (a missing field means no signal).
