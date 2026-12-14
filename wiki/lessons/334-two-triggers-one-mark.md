# Lesson: a new Stop-hook block must not shadow, or be shadowed by, an old one (#334)

The firm restart ask (context > 150k or 2 compactions) fires at any stop, so it sits before the WAITING branch and beats the older soft hint (`restart_hint`) and the idle ask (100k). Two old tests then failed for a good reason: a test transcript of "150k" is really 150,005 tokens (the helper adds 5), just over the new limit, and the R3/R4 test used 2 compactions. Fix the tests so each threshold stays separable (idle test at 120k, hint test at 1 compaction), do not loosen the new rule.

Pattern: one-shot mark file per ask, holding `session ask-count epoch`. A restart gives a new session id, so the mark resets by itself, with no cleanup code.

Check: after adding a block to a hook, run the whole suite, and read each failure as "which rule now wins?" before editing the test. Run it detached (see #358).
