# Lesson: test a config folder by running its real reader on every real line, not on hand-made fixtures (#3436)
Topics: testing deploy-and-services

The retired-units.d lines are read by tools/write-qa-notes (lane_runner). Its tests used fake lanes and fake lines, so five real lines that gave no runner went unseen: two named `pain-scorer` (not a unit), two named the lane job `ci-health` (lane_runner only looked for a job named OLD), and `check-manager-session`, which nothing runs since #2619.

- Do: one test that loads the reader and feeds it every line of the real folder; a copy with one bad line must fail.
- Gotcha: a unittest selector like `python3 -m unittest tests.x` errors at import when tests/ is no package; "FAILED (errors=1)" in 0 s is not a caught mutation. Run the file itself.
