# Lesson: a manual "and then" step gets skipped; hook it to the event (#645)

The plan said "after the user's gsu: audit + after" as a manager step. It was skipped once, the card stayed in Pending approval, was planned again and ran twice. Fix the cause, not the memory: call the step from the code that already notices the event (the run watcher), once per run id, with a state file. Add a second guard where the damage would happen (`plan` skips a card that already passed with the same steps), because one automation can still fail.

Also: a helper whose side effect matters (the board move) must run first and not depend on a nicety (a note that secretary may refuse, e.g. an open ask).

Check: `bash tests/test_approval_queue.sh` tests 43-47 and `modules/claude/sudo-window/tests/test_watch_gsu_runs.sh` W20-W22. Mutations: disabling the skip, the once-per-run check or the stderr line each fails a test.
