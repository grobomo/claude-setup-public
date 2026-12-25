# Lesson: a reader with a "last 24 h" window takes `now` as an argument, so tests use fixed fixture times and only one check uses the real clock (#2896)
Topics: testing comms-app

- What happened: the recent.md check wrote fixture lines relative to a fixed NOW, but refresh_reception() reads with the real clock, so every line was "older than 24 h" and the section was empty.
- Rule: give the window reader a `now=None` parameter (master_log_lines(now)); unit checks pass a fixed now; the one end-to-end check writes fixture lines relative to time.time().
- Check: modules/comms-app/tests/test_recent_master_log.py.
