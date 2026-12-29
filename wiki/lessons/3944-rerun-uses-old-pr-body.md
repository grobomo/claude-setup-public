# Lesson: a rerun or fix run reads the PR body as it stands, so refresh the body whenever the branch changes (#3944)
Topics: workers board-and-github
<!-- Index: Lesson: a rerun uses the old PR body, refresh it after each push (#3944) -->

A fix run or a re-run of a check does not rewrite the PR body: it works from the text already on the PR. After a fix commit the body still holds the old `git diff --stat`, the old test output and the old plan, so the grader and the manager read a description of the previous head. `tools/grade-worker-pr --preflight` flags the stale stat (exit 1) and `--fix-stat BODYFILE` rewrites it from the real diff (#926, #923).

Source: the worker run rules for `tools/grade-worker-pr` (#923, #926) and `changes_review(..., pr.get("body"))` in `tools/approve-pr`, which reads the body from gh at approval time. The original manager story of 2026-12-28 was not readable by this worker (card text only), so this entry records only what the tools show.

Check: after a fix commit, keep the body in a file, run `tools/grade-worker-pr --fix-stat FILE` then `--preflight FILE`, and `gh pr edit` with that file. `gh pr view N --json body` must show the new stat.
