# Lesson: a wait measured from a per-head file resets on every push (#1494)
Topics: workers testing

The approval marker is one file per head, so a re-approve after a branch update made a new file and the wait restarted. Measure from the oldest marker of the PR, not the one for the current head.
