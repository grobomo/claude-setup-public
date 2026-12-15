# Lesson: Stop hook tests fail when run from inside `claude -p` (#385)

`keep-working-on-stop.py` skips itself when a parent process is `claude -p` (#84). A worker run is such a process, so `test_work_hooks.sh` run directly showed 48 FAILs, also on a clean main. Not a bug in the change.

- Run the suite detached: `(setsid nohup bash TEST > OUT 2>&1 &)`, then read OUT. The parent chain no longer reaches claude.
- Check with a clean baseline (`git stash`) before blaming your change.
- Tool output past 120 s moves to the background: poll the file.
