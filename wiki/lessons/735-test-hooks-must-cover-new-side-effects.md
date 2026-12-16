# Lesson: a new side effect needs the test hook in old tests too (#735)

I made `check-cpu-load.sh` append a CSV row under `~/.local/state`. The existing tests 13a/13b ran the script without the new `LOAD_CSV` hook, so the test run wrote into the real state file (found with `ls` after the run, then deleted).

**Lesson:** when a check gains a write, grep every existing test that calls it and point the write at a temp path. Then run the suite once and `ls` the real path: it must not exist.

Also: `ps` comm `claude` covers bundled tools (ugrep), and a shell wrapper's command line can mention any script name. Count by the executable's basename and the script argument, not by `grep` on the whole line.
