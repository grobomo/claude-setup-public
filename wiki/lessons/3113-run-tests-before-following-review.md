# Lesson: before applying a review fix that deletes a line, run the tests that guard that file (#3113)
Topics: testing workers

The auto-review of #2750 asked to drop the `pain-margins` entry from `modules/phase5/report-tasks.json` as out of scope. Dropping it fails `tests/phase5/test_replies_live.py` (`test_every_report_script_is_listed`): every `tools/report-*` must have a reporter task. The entry was required, not scope creep.

How to apply: grep `tests/` for the file name before removing a line a review calls unneeded; if a test enforces it, keep it and explain in the PR body (the review allows that).
