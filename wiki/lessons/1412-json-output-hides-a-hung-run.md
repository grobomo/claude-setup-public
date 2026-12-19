# Lesson: with `claude -p --output-format json` a 0-byte output proves nothing, watch the session transcript instead (#1412)
Topics: workers shell-and-scripts

The router starts workers with `claude -p --output-format json`. That mode prints one JSON object when the run ends, so CARD.out is 0 bytes for the whole run. A run killed by `timeout` (rc 124) therefore always shows "out 0 bytes, last message: empty", whatever it was doing. The size cannot tell a hung run from a busy one.

What a live run does write is its session transcript under `~/.claude/projects` (one line per message and tool result). `tools/silent-watch PID 10` writes one stderr line (CARD.err) if nothing there changed for 10 minutes, and the no-PR router note carries it. Ten minutes: far beyond a slow tool call or test run, far below the 60 minute kill.

Rule: to judge whether a run is alive, check activity (transcript mtime), never the size of a buffered output file.
