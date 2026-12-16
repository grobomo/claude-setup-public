# Lesson: shell_text() puts quote ends on their own lines (#718)

The task-line hook split a command into segments with `shell_text()`. That function puts the ends of a quoted string on their own lines, so `tools/doing "#700 x" 2>&1 | tail -1` left the tail `" 2>&1` as a segment. It matched neither `cd` nor an allowed command, and the hook denied a safe command (2026-12-15).

- Segment-based checks must handle tail segments that start with leftover quote characters.
- Allow only the narrow safe form (fd copies like `2>&1`, or output to `/dev/null`), after stripping leading quotes. Keep `fullmatch`, not `match`, so trailing junk is denied.
- Keep the segmenting itself: `$(...)` inside quotes must still be checked as its own segment.

Check: `bash modules/claude/continuous-work/tests/test_require_task_line.sh` prints fail=0, and the case `2>&1 rm y` is denied.
