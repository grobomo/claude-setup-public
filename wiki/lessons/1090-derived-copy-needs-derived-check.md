# Lesson: when a deployed file is "mine plus a block", build the expected file once and use it for both write and check (#1090)

The worker CLAUDE.md was a plain copy, checked by sha256. Adding a block to it meant the check would fail forever. Build the wanted content in a temp file (mine + block, block skipped if already there), write that, and hash that. Re-runs then change nothing.

**Lesson:** a file derived from a source is checked against the derived content, never the raw source.
**Gotcha:** a source without a trailing newline glues its last line to your block; add the newline first (tested).
