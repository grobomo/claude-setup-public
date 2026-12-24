# Lesson: a docs-only PR body must name the check that is its test and show the run-local-tests result (#2737)
Topics: testing workers

The auto-review of #2403 flagged "tests FAIL: no test file changed" because the body did not say why. For a docs-only lesson no test file applies: the test is `python3 tools/build-wiki-topics.py --check` (and `tools/list-lessons`). Say so in the body.

Also run `tools/run-local-tests` and paste its result (exit code) in the body. "Runs in the pre-push hook" is not a result.
