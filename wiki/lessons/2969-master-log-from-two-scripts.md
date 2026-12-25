# Lesson: log success where the work happens, only failures in the wrapper (#2969)
Topics: remote-workers

When a wrapper (worker-ctl) calls a worker (worker-launch) and both write master-log lines, let the worker log started/stopped and the wrapper log only the failures it alone sees. Otherwise each start gives two lines. Write the log call through one best-effort helper (timeout 5, all errors ignored) and test a missing writer: the exit code must not change.
