# Lesson: pain dedupe happens when the hub stores, so a spool can hold many copies of one pain (#2306)
Topics: testing

- What happened: card #2306 asked for "one spool entry" after ten raises of the same pain. The code works another way: `tools/pain-raise` gives every call a new random key, so with the hub down each `--retry-s 0` tick adds one spool line (ten ticks, ten lines).
- Where dedupe really is: `modules/pain/fingerprint.py` masks digits and hashes in the subject, and the hub merges a repeat fingerprint into its open case (`signal_count` goes up). Ten spooled lines replay into one case.
- Rule: test dedupe at the hub (count cases), not at the spool or the call count. Add a control test (another subject gives a second case), so a "merge everything" bug cannot pass.
- Test: tests/pain/test_detector_dedupe.py.
- Update (#2338): #2319 changed the spool to keep one entry per fingerprint, so ten hub-down ticks now leave one spool line (replayed: signal_count 2, not 11).
