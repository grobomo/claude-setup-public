# Lesson: make the fake serve the wrong answer, so only your own check can stop it (#2163)
Topics: testing security

A real hub filters verdicts by sha, so a test against an obedient fake would pass even if the tick had no sha check of its own. The fake hub in tests/phase5/test_review_tick.py ignores the sha query and serves a verdict of an OLD sha. Then deleting the tick's own sha check fails the test (shown with tools/run-mutation). Rule: when a layer below you enforces a rule, test your layer against a fake that breaks the rule.
