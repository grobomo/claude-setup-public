# Lesson: a race test must force the window, not add load (#2236)
Topics: workers

1000 threads did not overlap in the tiny read-to-commit window of a claim, so a read-outside-lock mutant passed. Patch the read (test only) with a 2-party barrier: both claims read before either writes. Real code: 201 + conflict, in 0.1 s. Prove it with tools/run-mutation: the mutant must say CAUGHT.
