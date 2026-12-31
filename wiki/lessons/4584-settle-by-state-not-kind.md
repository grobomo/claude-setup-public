# Lesson: a rule that settles "open" rows must match every row that is open, not one kind name (#4584)
Topics: testing workers

The answer row settled only kind flag rows (#3464), so a refused done row (#2076), also open, kept coming back. When a new row type can need attention, check every rule that clears attention. Compare ids by value (int), since writers differ in type. Test: tests/test_stop_refused_done.py.
