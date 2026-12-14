# Lesson: a date rule needs a test on each side of the boundary (#191)

The "due" rule (talk every N days) is easy to get wrong by one day, and a test with a clear-cut case (last talk 100 days ago) passes either way. The test `test_due_boundary` checks day N-1 (not due), day N (due today), day N+1 (1 over). Flipping `>= 0` to `> 0` fails it; a mutant is the proof the test bites.

Also: my first expected value in `test_today_list_order` was wrong, not the code. When a test fails, work out the expected value by hand before touching the code.

Check: `python3 -I modules/social-secretary/tests/test_friends.py`, then change `>= 0` to `> 0` in `days_overdue` and see it fail.
