# Lesson: a race test needs a pause inside the lock to be deterministic (#2044)
Topics: testing

Two bumps started together may not overlap, so a no-flock mutation can survive. Add a test-only env pause inside the critical section (`EPOCH_HOLD_SECONDS`): then without the lock both read the old value and both win, and the test fails every time.
