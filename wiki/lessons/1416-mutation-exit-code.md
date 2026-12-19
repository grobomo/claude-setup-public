# Lesson: a mutation test command must exit non-zero when a check fails (#1416)
Topics: testing

`tools/run-mutation ... -- bash -c 'test | grep; true'` always exits 0, so every mutant looks NOT CAUGHT. Pass the test script itself: it exits 1 on any failure.
