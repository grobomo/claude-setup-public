# Lesson: a detached job signals "done" by a result file written last, via mv (#1487)
Topics: workers shell-and-scripts

The router used to run the PR review inline (up to 15 min) and held its flock the whole time (#1487). Now it writes the reviews row as "pending", starts the review detached under `flock -n` and `timeout`, and returns. The wrapper writes stdout to `JOB.out` and the exit code to `JOB.rc.tmp`, then `mv`s it to `JOB.rc`. A rename is atomic on one filesystem (rename(2)), so a tick that sees `JOB.rc` knows the output is complete.

- Done = the rc file exists. Running = the flock is held. Neither, past the timeout = lost: clear "pending" so the normal retry gap applies.
- Take the result with `UPDATE ... WHERE verdict='pending'`: only one tick can win it, so no double post.
- Tests of the old inline path keep working with a short in-tick wait (`ROUTE_REVIEW_WAIT`), while the new test runs without it.
