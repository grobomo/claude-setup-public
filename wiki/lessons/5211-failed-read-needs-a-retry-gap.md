# Lesson: a cache only stops repeat calls when the read succeeds; stamp the failed try too (#5211)
Topics: board-and-github testing

A reader that falls back to a live call when its copy is old retries on every run if the call fails (no copy is saved). During a rate limit that makes the limit worse. Write a stamp on each try and skip the call until it is old. Test: run the reader twice against a fake that always fails and count calls. Also: a detached child shows "systemd" as its parent; set a marker env var so the call log names it.
