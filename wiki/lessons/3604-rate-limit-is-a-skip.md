# Lesson: a producer stopped by GitHub's rate limit has no data now, so skip it like exit 3; reuse the gh_limit pattern and exit code instead of inventing new ones (#3604)
Topics: board-and-github testing

tools/fill-pain-inputs failed the whole pass when one producer hit "API rate limit exceeded". The fix matches the same regex as SECONDARY_RX in tools/gh_limit.py and its RC_BLOCKED (75), so one rule covers both.

Gotcha: a new case that leaves a file behind can break a later test that expects the file to be absent; clean up after the block.
