# Lesson: a SIGTERM handler that names the read in progress turns a silent kill into a diagnosis (#3694)
Topics: ingest

Track the current blocking read in one module variable, and let the TERM handler print it and `sys.exit(143)`. SystemExit unwinds `subprocess.run`, which kills the child, and a state file written only at the end of a pass stays untouched. Gotcha: a fake `--board-cmd` is split on spaces and gets `cards-json` appended, so test with a script file, not `sleep 30`.
