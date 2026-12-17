# Lesson: a cap test must be asymmetric to catch a changed cap (#916)

score-manager caps the time one router beat counts (15 min for the starved line, 5 min for idle). My first cap test used a gap that gave the same share under both caps, so changing 15 to 5 min was NOT CAUGHT by the mutation check.

Fix: use a gap longer than both caps (for example 30 min) mixed with short gaps, so the expected share differs per cap. Pattern: a boundary test needs input where the right and the wrong constant give different answers; then run the mutation to prove it.

Check: `sh modules/claude/daily-reflection/tests/test_score_manager.sh` (cap test), and `tools/run-mutation` with cap 15 -> 5 min must fail it.
