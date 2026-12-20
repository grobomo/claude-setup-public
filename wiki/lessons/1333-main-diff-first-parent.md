# Lesson: on a main push diff against the first parent, so a merge does not rerun what the PR just passed (#1333)
Topics: ci testing

The merge train only merges a PR whose up-to-date head passed, so a full test run on main repeated the same jobs on the same tree and filled the 20-job Free plan queue. Diff `HEAD^1..HEAD` (the first parent is the old main, also for a merge commit) and keep a daily `schedule` run as the full safety net. Put the choice in a script (`tools/ci-pick-jobs`) instead of inline YAML: it can then be tested in a fixture repo. Workers cannot push `.github/workflows/` edits, so the workflow part goes to the manager.

Check: `bash tests/test_ci_pick_jobs.sh`.
