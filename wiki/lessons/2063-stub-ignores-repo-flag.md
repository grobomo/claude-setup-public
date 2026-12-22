# Lesson: a test stub that ignores -R hides a wrong-repo bug; make it log -R and assert it (#2063)
Topics: testing

check-main-red healed revert cards in the public repo while tools/board files them on the board repo (key REPO). The stub gh ignored -R, so CI passed. Log the full argument list in the stub and assert the repo per call.
