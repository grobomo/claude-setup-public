# Lesson: a test that "proves cleanup" must first create the thing it cleans (#290)

The S26b check ("no word now: old hint file removed") passed, and still passed with the removal code turned off: the test helper `start()` wipes the output folder before every run, so there was never an old file to remove. Fix: seed the stale file in a folder the helper does not touch, then run. Check: for every "X is gone afterwards" test, mutate away the removal and watch it go red; if it stays green, the test never had an X.
