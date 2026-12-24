# Lesson: reuse a hyphenated Python tool with importlib, never copy its list (#2138)
Topics: security python

`tools/scan-for-private-data.py` cannot be imported by name (the hyphen), so the secretary loads it with `importlib.util.spec_from_file_location` and calls its `denylist()` and `mask()`. One deny-list then serves the scanner and the reply check; a copy would drift.

Gotcha: a new stderr warning breaks tests that compare `2>&1` output exactly (tests/test_secretary_repos.sh 8b). Pin the env the check reads (`PII_DENYLIST=...`) in such tests so they do not depend on the host's file.
