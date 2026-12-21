# Lesson: a time string in a shell command uses that tool's syntax, not systemd's (#1874)
Topics: shell-and-scripts testing

The folded cleanups runner gave `timeout` values like `3min`. systemd accepts `min`; GNU `timeout` takes only s, m, h or d, so every job failed with "invalid time interval". The test used `5s` in a fake job list, so it passed.

Also: a fold of timers must disable the old ones on upgrade, or both run.

Check: run the REAL default list through the parser (`timeout "$tmo" true`), not a made-up one. Test the shipped data, not a stand-in.
