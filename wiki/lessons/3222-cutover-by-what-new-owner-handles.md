# Lesson: a cut-over switch must hand over only what the new owner handles, not the whole queue (#3222)
Topics: board-and-github testing

Under the replies switch "new", `secretary next` returned early, so p0, alert, gsu-fail and chat items (kinds the hub never ingests) reached nobody. The fix filters by kind: the secretary skips only HUB_KINDS (comment, issue), the same tuple as KINDS in modules/ingest/ingest.py, and a test checks the two match.

- Rule: when moving work to a new owner, list what the new owner reads and switch off exactly that; keep one source of truth (or a test that pins the copies equal).
- Check: a test with one item of each side (a hub kind and a local kind) under the new switch.
