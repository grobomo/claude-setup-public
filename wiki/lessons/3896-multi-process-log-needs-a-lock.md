# Lesson: several processes writing one rotated log need a file lock, not RotatingFileHandler (#3896)
Topics: shell-and-scripts testing

The status log is written by every hook call of one agent, and two calls can overlap. The Python logging cookbook says logging to one file from several processes is not supported (https://docs.python.org/3/howto/logging-cookbook.html, "Logging to a single file from multiple processes"): each process rotates on its own view of the size. The fix in modules/claude/continuous-work/status_log.py: flock a side lock file, check the size, rotate, then append with O_APPEND.

A mutation that removes the flock was not caught by a 2 x 400 line parallel test: O_APPEND alone already keeps small writes whole, and the race window is only in rotation. So a "no lost line" test does not prove the lock; the lock is kept because the docs say so.

Check: bash tests/test_status_log.sh ("parallel no loss").
