# Lesson: a fail-closed signal must survive the tool's own error exit (#1336)
Topics: workers shell-and-scripts

The router ran tools/unblock-cards through `run()`, which raises on a non-zero exit and drops stdout. unblock-cards exits 1 when the blocked list is unreadable, so the new "#N: held" / "after: held all" lines printed in the same run would have been thrown away, and the held cards routed: fail-closed lines lost exactly when they matter. Fix: read stdout first, act on it, then raise for the exit code (router test AF3).

Also: a test helper `grep -c PATTERN missing-file || true` prints nothing, not `0`, so `[ "$(n)" = 0 ]` fails. Create the log empty first (`: >FILE`), then `grep -c` prints 0.

Check: for any "hold/deny" line a child prints, ask "does the caller still read it if the child exits non-zero?"
