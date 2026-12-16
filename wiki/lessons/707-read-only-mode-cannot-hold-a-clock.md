# Lesson: a "read-only" mode cannot run a threshold that needs to remember when it started (#707)

worker-alarm had two modes: `check` (saves state, prints when an alarm is past its threshold) and `show` (prints, saves nothing). Later every caller switched to `show` (office watchdog, comms app). With nothing saving the first-seen time, each call was first sight, so no alarm with a threshold (STUCK PR, CRASHED, HUNG: 15 min) ever showed. The tests even pinned the bug ("N0 show saves nothing"). Fix: `show` saves the first-seen times but not the repeat stamp or the log, under a file lock because two callers run at once.

Check: for each time-based alarm, ask "which caller writes its start time, and is that caller still scheduled?" If the answer is "a mode nobody runs", it never fires.
