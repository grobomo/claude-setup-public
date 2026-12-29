# Lesson: a "tell the manager once" job needs a sent marker written only after the hand-over succeeds (#3945)
Topics: deploy

Write PR.sent after the secretary call returns 0: a failed call stays pending and the next deploy retries, and a second run stays silent. The test has a fake secretary that fails once to prove both.
