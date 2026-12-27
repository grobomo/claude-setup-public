# Lesson: give each late step the time left minus a margin, not the whole time left (#3493)
Topics: testing
- A cap equal to the time left means the step ends exactly when the unit kills the pass: the kill line, not a skip line.
- Keep a margin so the skip is logged and later steps still log theirs.
- A sh trap runs only after the foreground child ends; a TERM test needs a short sleep.
