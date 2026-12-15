# Lesson: a test that "passes locally" can hide a missing env var and a wrong expectation (#542)

Two queue-order tests failed after a rebase. Cause 1: the test touched `$GH_MANY`, but the script never exported it, so `touch ''` failed silently and the fixture's extra cards never appeared (the list was empty, status 409). Cause 2: the expected strings were typed by hand and cut short ("102 10" vs the real "102 103"), and one expected the wrong order after a move to the end.

Check: when a test fails, print the real value first (a temporary `echo DBG ... >&2`), then decide whether code or expectation is wrong. Do not edit the expectation until the printed value is explained.
