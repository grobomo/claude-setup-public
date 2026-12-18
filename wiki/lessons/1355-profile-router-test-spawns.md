# Lesson: profile a slow test with cProfile on the tool under test, not by guessing (#1355)

The route test runs the router ~100 times; each run spawned propose-add-worker (a second python start, about 0.13 s) that no assertion needed. cProfile via `python3 -I -m cProfile -o FILE tool` inside the test's `r()` showed it at once. Fix: an env knob the test sets, plus a test that the knob works both ways. Measure CPU (`time` user+sys), not wall: shared runners are noisy.
Topics: workers shell-and-scripts
