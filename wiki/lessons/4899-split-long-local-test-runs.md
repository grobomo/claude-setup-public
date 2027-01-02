# Lesson: a full run-local-tests over many files passes the 10 min call limit, so finish it in --test chunks (#4899)
Topics: testing workers

Context: #4899 asked for a full tools/run-local-tests run for the files of #4318 and #4335. It mapped 188 suites with an ETA of about 1509 s; one call stops at 10 min (#1504), after 116 suites.

What worked: `tools/run-local-tests --list FILES` gives every command; take the test paths the first run did not reach and run them as `--test PATH` groups of about 35 (same sandbox and lock). Pick paths from the map output carefully: a helper such as modules/comms-app/tests/take-screenshots.sh is a mapped trigger path, not a test, and fails with a usage error if run with --test.

A single failure under load (test_parallel_runs.sh, 1 of 719 checks in one of its parallel copies) that passes on two reruns is flaky, not a regression; say so with the rerun output instead of hiding it.
