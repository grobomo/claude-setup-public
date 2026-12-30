# Lesson: a "write once" state file should record a row only after the hub took it, so a hub outage delays the row instead of losing it (#4378)
Topics: hub testing

tools/journal-flag-waits keeps the open flag items in a state file so a second run writes nothing. If it saved the state before (or regardless of) the journal call, a run during a hub outage would mark the wait as sent and the meter of #4067 would never see it. It adds an item only when cutover._journal returned True; test (f)/(g) in tests/test_journal_flag_waits.sh refuse the row with a fake unix-socket hub and check it is sent on the next run.
