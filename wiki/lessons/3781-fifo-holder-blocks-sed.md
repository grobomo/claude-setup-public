# Lesson: a step child that leaves its session keeps the output fifo open, so wait for sed with a bound (#3781)
Topics: security testing

setsid moves a child out of the step's process group, so the kill of the group misses it. If it also kept stdout, it holds the fifo write end and sed never sees EOF; a plain `wait` on sed then blocks the step exit line. run_one now gives sed and tail 3 s after the step ends, then stops them.

Check: `bash tests/test_gsu_run_one_own_session.sh`; undo the loop with tools/run-mutation and the test fails.
