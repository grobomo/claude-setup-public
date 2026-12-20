# Lesson: systemd EnvironmentFile has no inline comments (#1413)
Topics: workers testing

`A=1  # on` makes A the text "1  # on" (man systemd.exec: only whole lines starting with # or ; are comments). A test `= 1` then fails silently and the merge sweep stayed off. Put comments on their own line. `tools/lint-env-files` now flags this each wake tick (log line "env lint:") and at install.

Check: `python3 -I tools/lint-env-files` prints nothing and exits 0.
