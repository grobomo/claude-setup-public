# Lesson: keep a new state set in its own file when a test pins the old file's shape (#2932)
Topics: deploy-and-services testing

I first put the "open alarms" list inside state.json; tests/watchdog/test_start_repair.py compares that file exactly and failed. A side file (open.json) added the feature without touching the pinned format. Also: fire on a state change (ok -> fail), not on every failure, or the log fills with repeats.

Check: `bash tests/test_watchdog.sh` and the new module test both pass.
