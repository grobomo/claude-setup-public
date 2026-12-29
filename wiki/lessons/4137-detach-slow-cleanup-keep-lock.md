# Lesson: run slow end-of-job work detached, but keep the run lock until it ends (#4137)
Topics: gsu

A user waits at the terminal for the script to return, so slow bookkeeping (an audit that scans the disk) goes in a detached job. The job inherits the lock fd, so the next run waits for it instead of racing. **Lesson:** time each part first (the whole-disk find was 99% of it) and test with a fake slow part, not the real one. Gotcha: a function cannot run under setsid; ignore HUP and redirect all output instead.
