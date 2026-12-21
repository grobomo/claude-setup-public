# Lesson: a segment splitter that blanks quotes hides flags after a quoted argument (#1765)
Topics: testing shell-and-scripts

Turning the old deny hooks into regex rows on `splitter.segments()` lost four old cases: `shell_text` replaces quoted text with newlines, so `board add "t" "b" --label worker-ok` becomes three segments and no row sees the whole command. The old hooks read the raw command for those checks.

- Pin such gaps in `tests/hooks/fixtures/known-gaps.json` with a test that they are still allowed: the gap is visible, and fixing it turns the test red so the list gets updated.
- Prove a row is reachable by asserting its deny fixtures end on that row id (first match wins), not just "denied".
