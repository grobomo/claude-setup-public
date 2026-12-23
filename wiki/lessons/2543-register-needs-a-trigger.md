# Lesson: a register test must also be mapped to run when its subject changes (#2543)
Topics: testing

A check that every README is registered only ran when a tests/ file changed, so a new README broke main unseen. Map every folder that holds the subject in tools/local-tests.d, and make the register test fail on any path the map misses. Gotcha: a fixture repo for the test needs its own conf file.
