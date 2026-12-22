# Lesson: force a race window from the test; do not hope many threads hit it (#2129)
Topics: workers
<!-- Index: Force the race window in a test || #2129 -->

1000 threads missed a read-then-write claim, because the window is microseconds (#2122). A Barrier(2) in a patched read makes both threads finish the read before either writes: the bug shows every run, in 0.2 s. Patch from the test, no hook in product code.

**Lesson:** call the layer under any request lock directly; a lock around the whole request (hub handle) hides the race you want to test. Prove it with a mutant: run-mutation CAUGHT on the new test, NOT CAUGHT on the old.
