# Lesson: a stub that logs argv must flatten it to one line per call (#1335)
Topics: testing shell-and-scripts

The desk passes a multi-line prompt as one argument. The test stub logged `$*` with printf, so one call wrote 30 lines and every "number of calls" check (and the session id built from the line count) was wrong. Log one line per call (`tr '\n' ' '`), then count lines.

Also: a lock test needs a holder in the background (`flock -n 9 && sleep 3`) and a `wait` before the next run, and `trap rm -rf` hides the temp dir while debugging; allow a KEEPT override.

Check: `bash tests/test_run_live_desk_session.sh`.
