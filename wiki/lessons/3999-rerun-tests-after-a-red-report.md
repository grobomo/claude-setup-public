# Lesson: after a red report, re-run the tests on the new head and date the result in the PR (#3999)
Topics: workers testing

A PR body claimed "rc=0, 50 ok" from before the manager saw run-local-tests fail. A result is only valid for the head it ran on.
Check: the body names the head sha and date of the last full `tools/run-local-tests`.
