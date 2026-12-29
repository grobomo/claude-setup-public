# Lesson: make the safe run the default run: a test that re-execs itself into the sandbox beats a rule to "use the runner" (#4089)
Topics: testing

RCA 0040 found a hand run of `bash tests/X.sh` with the real gh login. A note said to use the runner; the hand loop was still quicker. Now `tests/lib/hermetic-header.sh` re-runs the test through `tools/run-local-tests --test`, which sets RUN_LOCAL_TESTS_SANDBOX=1 so the second pass goes on.

Pattern: a guard env var set by the sandbox, checked at the top of the script, `exec` into the sandbox when missing. A meta test with an allow-list that may only shrink brings the rest over time without one huge diff.
