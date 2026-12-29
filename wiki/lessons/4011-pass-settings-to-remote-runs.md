# Lesson: a setting that works for local runs must be passed to remote runs too (#4011)
Topics: workers shell-and-scripts

A feature added to the local path (--effort, #1089) silently did not exist remotely, because the remote start verb never carried it. When adding a run setting, grep every launcher (local and remote) and add a test that compares their command lines. A forced-command verb (worker-ctl) needs its own allowlist check: the router's check is not a security boundary.
