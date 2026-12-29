# Lesson: a SIGKILLed process can still answer kill -0 for a moment, so poll before calling it alive (#4132)
Topics: testing shell-and-scripts

T34 in tests/test_run_local_tests.sh checked `! kill -0 PID` right after run-local-tests killed a hung suite's process group. On a busy host the child was still dying (or a zombie not yet reaped), so the check failed 1 of 5 runs here (the one run with the full suite list loading the host). That flake is what the merge sweep reported for PR #3717 at commit 79c6a61; the PR's own test passed at that commit.

Fix: wait up to 5 s (50 x 0.1 s) for `kill -0` to fail, then check. A real "child not killed" bug still fails: the child is `sleep 300`.

Reuse: any "process is gone" assertion after a kill should poll with a short bound, not test once.
