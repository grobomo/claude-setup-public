# Lesson: a race mutant that a stress test does not catch may only mean the window is too small, so check what the mutant really is (#2122)
Topics: testing hub

A read-outside-the-lock claim passed the 1000-thread claim race (decision 0175, phase 1 exit report update): the read and the commit take microseconds, so threads rarely meet in between. The earlier "caught" result (PR #1589) came from a different mutant (check removed). When you rerun a named mutation, write down the exact edit; "read-then-write" can name two very different mutants. To prove a race guard, force the window (a test hook that waits between read and write) in a small test instead of adding threads.
