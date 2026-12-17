# Lesson: test a ranking boost with a fixture where it changes the order, or a mutation of it survives (#1159)

My first path-boost test passed with the boost set to 0: the boosted note already ranked first on plain BM25, so the test proved nothing. tools/run-mutation showed it (the mutant was caught only by an unrelated test). Fix: make the target note rank lower without the boost (longer, no title match) and assert the order differs with and without the path.

Check: run-mutation the boost constant to 0 and read which test names fail, not only CAUGHT.
