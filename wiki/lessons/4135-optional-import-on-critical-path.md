# Lesson: an optional feature must not sit on the critical path of a must-have one (#4135)
Topics: hooks

A hook that imports a helper for a nice-to-have log (status history) died on a missing file and lost the status line it exists for. **Lesson:** wrap optional imports in try/except ImportError with a no-op stand-in, and alarm on "newest status older than the running route", not only "status exists".
