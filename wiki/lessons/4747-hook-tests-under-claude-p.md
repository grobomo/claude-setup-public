# Lesson: a Stop hook test run under claude -p must switch off headless() itself (#4747)
Topics: testing workers

keep-working-on-stop.py walks its parent processes and lets the stop through when a `claude -p` is above it, so a test that pipes JSON into the script as a worker gets "skip: headless" and no block. Load the module with importlib, set `headless = lambda: False`, then call `main()` (tests/test_manager_watch_notes.sh). Also: `git checkout FILE` to undo a mutation undoes your own edits too; use a backup copy.
