# Lesson: a tool that runs git must pin its repo dir, because a systemd service without WorkingDirectory runs in $HOME (#1511)
Topics: git systemd

The batch builder called plain `git rev-parse origin/main`. Its tests ran inside a repo, so they passed; the sweep's service had no WorkingDirectory, so every live run failed with "not a git repository" and the train fell back to serial merges for a day (#1420). The sweep logged only "rc 1", which hid the cause.

- Run repo git calls with `cwd=` (or `git -C`) set to the script's own clone; let tests override it with an env var.
- Add one test that runs the tool from a directory outside any repo.
- When a caller logs a child's failure, log the child's last stderr line too.
