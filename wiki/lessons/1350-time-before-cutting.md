# Lesson: log where a slow tick spends time before you cut anything (#1350)
Topics: workers shell-and-scripts

A worker has no gh token, so it cannot measure the router on the real host. Guessing the biggest cost risks cutting the wrong phase. Add cheap timing first: one line per slow step and per slow command, quiet on fast ticks. Then the next tick shows the split, and the cut is chosen from data.
