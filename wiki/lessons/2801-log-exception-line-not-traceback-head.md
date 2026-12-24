# Lesson: log a traceback's last line, its first line names nothing (#2801)
Topics: router

A Python traceback starts with "Traceback (most recent call last):" and ends with the exception. Logging only the first stderr line hides the cause; keep first and last.
