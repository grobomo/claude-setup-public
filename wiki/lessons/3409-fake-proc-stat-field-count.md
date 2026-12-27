# Lesson: a fake /proc stat line must have field 22, or every run looks dead on the next tick (#3409)
Topics: testing workers

The pin test (#3384) faked /proc/PID/stat with one field too few. The router reads the start time at field 22, found none, and called the run ended on the next tick. One-tick checks still passed, so a check like "tick 2 does not stop W" passed for the wrong reason.

How to apply: when a test makes a second tick, first prove the run is still alive (or the stop shows up after the guard is removed: run-mutation). Count fields with python's split after the last ")" -- index 19 is the start time.
