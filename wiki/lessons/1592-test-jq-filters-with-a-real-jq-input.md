# Lesson: a fake gh that returns post-jq numbers leaves the jq filter untested (#1592)
Topics: workers

A mutation of the jq filter inside check-main-red survived: the test's fake gh ignored `--jq` and printed the final counts, so the filter never ran. Mutate the shell logic the fake does exercise (thresholds, marker file), and say in the PR which part is unproven. Also: a Python `str.replace` of `exit 0\n` hit two lines; read `git diff` after every scripted edit.
