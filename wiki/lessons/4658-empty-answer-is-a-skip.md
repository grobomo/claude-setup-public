# Lesson: when a person can skip a prompt on purpose, give "skip" its own result, or every skip reads as a failure and comes back (#4658)
Topics: security

The gsu ask steps logged FAILED each time the user pressed Enter past a prompt they meant to leave for later (3 runs in a row for #1970). The fix asks first ("Enter alone: skip it") so the window, not the step, knows the answer was empty, and the queue reports SKIPPED (no input) with no card note. Pattern: decide the intent before running the step; a step's exit code cannot tell "skipped" from "wrong".
