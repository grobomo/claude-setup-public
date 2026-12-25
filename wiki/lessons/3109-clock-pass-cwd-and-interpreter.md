# Lesson: a job run by systemd-run starts in $HOME, so cd to the repo and name each step's interpreter to match its shebang (#3109)
Topics: clock testing

- systemd-run user units start in the home dir; `gh` then fails with "not a git repository". The --pass branch must `cd "$root"` itself.
- `bash FILE` on a Python file gives a syntax error; check the shebang (`head -1`) of every step before choosing the launcher.
- Test pattern: replace the interpreter path with a shim that logs argv and `pwd`, and run the pass from `/` so a missing cd shows.
