# Lesson: every writer of a task line needs the same "not a worker's card" guard (#818)

Three tools write task lines: tools/doing, the secretary's focus_board and the 5-min timer (write-task-line-from-transcript.py, #545). Only focus_board refused a card a worker should take (#763). Right after the manager wrote a worker spec, the timer asked Haiku "which card was the manager on?", got the new card, and ran tools/doing. The card moved to Now with Agent claude, and the router (which routes only Queued cards) skipped it while two workers sat idle. Seen on #816 and #817 on 2026-12-16.

Check: list every writer of `status/*.task` (`grep -rln 'doing\|--task' tools modules`); each refuses a worker-ok card unless told to take it, and a test covers it.
