# Lesson: a "calls so far" count breaks when the suite runs slower (#881)

SC5 checked that the schedule script had run exactly once in total. An earlier check (PC8) already hit /schedule. The server caches 30 s. On a quiet machine PC8 and SC5 fell inside one cache window, so the count was 1. With two suites running at once the suite was slower, the cache expired between them, and the count was 2.

Rule: a test that depends on a cache window must not depend on how long the earlier tests took. Read the counter before the action and compare the difference, and accept the cached case (0 new runs).

Check: run the suite twice at once (modules/comms-app/tests/test_parallel_runs.sh); it must pass. Mutation: set the cache check to `< 0`; SC5 must fail.
