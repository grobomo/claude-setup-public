# Lesson: a safety lint must scan every language a test can be written in (#1814)
Topics: testing shell-and-scripts

The `--user` verify lint scanned only `*.sh`, so a Python test ran `systemd-analyze verify --user` on the real runtime dir and broke the user manager for 68 min (lesson 41). Fix: the lint now also reads `*.py` (list form, call window) and the test sets a scratch `XDG_RUNTIME_DIR`.

- Check: when you add a lint, grep for the same danger in other languages first.
- Gotcha: argv lists put the tokens on separate lines, so match a window, not one line.
