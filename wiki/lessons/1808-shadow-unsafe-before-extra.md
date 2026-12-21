# Lesson: in a builds shadow, test "unsafe" before "extra", and ration the full runs in code (#1808)
Topics: testing workers

A card the dispatcher would start that the router did not is only `extra` when nothing makes it unsafe: check blocked, manager label, live run, open PR (not its own waiting one), freeze list and free slots first. A card with its own PR waiting is the one open PR that stays `extra`. A router-only card is `missing` unless a reason is given. The "at most 3 full no-write runs" rule is a marker-file budget (idempotent per run id), so a fourth run is refused by code and a test, not by a note. Mutation: dropping the `blocked` label check fails the unit test.

Check: `python3 -I tests/phase5/test_builds_shadow.py`; `bash tests/harness/scenarios/shadow-builds/run`.
