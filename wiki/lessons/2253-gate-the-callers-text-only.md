# Lesson: a claim gate must judge only the caller's words, never the tool's own fixed prefix (#2253)
Topics: shell-and-scripts testing

answer-flag --done put "done, no change:" in front of REASON before the claim gate saw it, so every --done answer carried a "done" claim the caller never wrote. Fix: gate the caller's text first, add the tool's prefixes after. Gotcha: an old test that relied on the prefix to trigger the gate stopped triggering it; give such a test a real claim word in its own text. Check: a fake CLAIM_GATE_HOOK that records the judged text shows exactly what is judged.
