# Lesson: set a "time left" floor from the job's own recorded run times (p90), not a fixed guess (#3546)
Topics: workers testing

The second planner draft had a fixed 300 s floor, but real drafts take 900-1500 s, so a chain draft that started with 300 s left was always cut. Recording `draft_s` on every tick row lets the floor follow the real p90 (nearest rank, newest 20 rows), with a safe default (900 s) until 5 rows exist. A cut optional step must exit 0: the first post already did the job.
