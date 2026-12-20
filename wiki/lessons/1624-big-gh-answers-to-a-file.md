# Lesson: read a big gh answer from a file by line, and keep only what you need (#1624)
Topics: memory python

`subprocess.run(capture_output=True)` holds the whole answer as bytes plus text, then `splitlines()` and `json.loads` hold it again: about 3-4x the size at once. write-qa-notes read 500 issue bodies (10 MB) and peaked at 47 MB on a fixture, 19 MB after: gh writes to a temp file (`gh_limit.run(out_path=...)`), the tool reads one line at a time and cuts each body to its "#N" mentions.

- **Lesson:** measure a peak with `RUSAGE_CHILDREN` in a fresh wrapper process: it is a running maximum over every child ever waited for, and a fake child that loads the fixture hides the real number.
- **Lesson:** a systemd `MemoryHigh=`/`MemoryMax=` on the unit turns a memory regression into a throttled unit, not a host-wide incident.
- Not proven: the 548 MB seen in the journal was not reproducible here (no live data); the real peak may also include child processes (`board cards-json`) and page cache counted by the cgroup.
