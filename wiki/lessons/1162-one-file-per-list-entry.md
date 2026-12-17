# Lesson: a list every PR appends to must be a folder of one file per entry (#1162)

Every PR that added a test CI does not run appended a line to the end of tests/ci-not-run.txt, so two open PRs always conflicted (#868 hit it twice). Same cause as #318 for lessons. Now it is tests/ci-not-run.d/, one file per test (path with "/" -> "__", content = reason). Different entries are different files, so they never conflict.

Check: `ls tests/ci-not-run.d` and `bash tests/test_ci_not_run_dir.sh`.
