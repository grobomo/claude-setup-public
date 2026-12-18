# Lesson: a role that shows in /agents must write a journal on every applied run, skips included (#1352)
Topics: workers comms-app

The view reads only journal files, so a role that logs to journald alone shows "no data". Write the journal in a wrapper around the run, so every exit path (cooldown, full backlog, failure) is covered, and prune it there too.
