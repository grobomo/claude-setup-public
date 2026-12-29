# Lesson: when the reply names its evidence entry, map it in code, never let the model pick (#4084)
Topics: testing workers

check-claims asked a model to choose the evidence entry per claim, while the reply already said `(evidence N)`. The pick varied, so true quotes were refused and verdicts flipped. Whatever the author states precisely belongs to code; the model should judge only a fixed pair. The test for such a gate must make the fake model choose the WRONG entry, not the right one.

Check: tests/test_check_claims_evidence_tag.sh.
