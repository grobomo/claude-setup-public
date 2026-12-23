# Lesson: when test files collide in one process, wrap a per-file loop in one command (#2238)
Topics: testing

`unittest discover` runs all files in one process; files written to run alone then collide (80 tests, 24 errors). Give the per-file loop one name (`tools/run-runner-tests`) so nobody reaches for discover. Prove the exit code with a mutant that ignores a failure.
