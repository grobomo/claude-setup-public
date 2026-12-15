# Lesson: a runner must never exit non-zero without naming the suite (#565)

- Cause found: `subprocess.run(..., text=True)` raises UnicodeDecodeError when a suite prints non-UTF-8 bytes. The runner died with a traceback and rc=1, and no FAIL line. I could not reproduce the exact flake from PR 356, so this is the one cause I proved, not necessarily the only one.
- Fix: decode with `errors="replace"`; catch any per-suite exception and report it as a FAIL; a top-level catch prints a FAIL line too. Each FAIL shows the exit code and, if no marker line matched, the output tail.
- **Lesson:** a test whose assertion text also appears in the command line proves nothing. My first check grepped "exit 3", which matched the command echo. Anchor on the indented reason line, then mutate to prove it.
