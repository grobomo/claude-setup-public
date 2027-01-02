# Lesson: a read-only agent gets memory by writing tagged reply lines that the server parses and stores, then reads them back from its context files next run (#4867)
Topics: comms-app

The receptionist has only Read, Grep and Glob (decision 0260). Giving it a Write tool would break that boundary. Instead it writes `REMIND:` lines, the same way it writes `ROUTE:` lines; the app server (the only writer, decision 0240) appends them to the notes chain and copies the open ones into recent.md on every run.

- Reuse the existing store and add new event kinds; make the old reader skip them, or they silently change the old records (here: a note's `last` time). A test that only checks "the old list is still empty" misses that. Check a field of an existing record.
- Check: modules/comms-app/tests/test_receptionist_reminders.py loads the server module fresh for the second run, so only what is on disk carries over.
