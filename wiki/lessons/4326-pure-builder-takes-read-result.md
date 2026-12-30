# Lesson: keep a pure builder pure by passing it the result of a read, including the failure reason (#4326)
Topics: workers testing

The brief builder in modules/runner/brief.py takes data, not files. To add a read of routes.db, a separate `read_assignments()` does the read and returns `(rows, None)` or `(None, WHY)`; the builder only formats. A failed read becomes one line, "assignments: not read (WHY)", and the run goes on. Tests can feed rows or a fake sqlite file without a process.
