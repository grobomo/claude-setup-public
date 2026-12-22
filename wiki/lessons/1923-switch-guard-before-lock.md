# Lesson: put a cut-over guard before any lock or db open, and keep --stop-all working (#1923)
Topics: workers testing

A "new" switch must make the old tool touch nothing, so the guard goes before the lock file and the db. Stop commands stay outside the guard so the old workers can still be stopped. Read the switch from the same state dir as the sibling guards (STATE_DIR), or the test and the live run disagree.
