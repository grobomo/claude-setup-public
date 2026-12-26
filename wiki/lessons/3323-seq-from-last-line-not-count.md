# Lesson: take a chain's seq from the last line's data, never a line count (#3323)
Topics: pain
When a log rotates into segments, a line count restarts at 1 in each file. Read seq from the newest non-empty segment's last line, and test it with a tick after the rotation (one tick is not enough: len+1 happens to match then).
