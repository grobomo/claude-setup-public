# Lesson: when a worker's file keeps a state alive, record the end in your own dir (#778)

A worker killed by the run timeout left a task line "#770 ..." in its own status dir. The router freed the card (Queued), but `board sync-now` read the worker's line (fresh for 2 h) and pulled the card back to Now, so the worker starved. The router cannot write another user's files, and `route-act release` only removed its own copy.

Fix: `route-act release` also writes STATE_DIR/ended/NAME.json (card, time). `record-claude-status.py --now` skips a worker's task line for that card when the line is not newer than the mark. A new `tools/doing` or a new route start writes a newer line and counts again.

Pattern: a reader that trusts files it does not own needs a "ended" marker from the one who owns the decision, compared by time, not a deletion of the other's file.

Check: test_record_claude_status.sh (778 lines); mutate the time comparison and it fails.
