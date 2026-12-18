# Lesson: a background `sleep 60 | script` in a test keeps CI's output pipe open for 60 s (#1356)
Topics: testing ci

A test started a fake viewer as `sleep 60 | script ... &`. The `sleep` kept the test's stderr, which CI (and `| tail`) captures through a pipe, so the reader waited for it to exit: the wake test took 62 s piped but 19 s into a file. Fixed with `sleep 60 2>/dev/null |`. Other waits were plain fixed sleeps (`sleep 1` after each run, 5 s lock holder, 10-15 s timeouts); each now has an env knob or a poll.

Check: time a test as `bash T 2>&1 | tail -1`, not only to a file; and look for `&` jobs that inherit stdout or stderr.
