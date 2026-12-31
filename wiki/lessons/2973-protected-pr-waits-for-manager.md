# Lesson: a PR on a protected path waits on manager reviews, so tell the worker before the push (#2973)
Topics: workers board-and-github

PR 2557 (#2902, tools/board) waited 4.2 h (limit 4, scorecard #325). Timeline: opened 06:52; the merge sweep refused it at 07:05 (protected path, decision 0068); first manager review 09:27 (2.4 h later); fix, refused again 09:47; second review 10:20 (a test gap); fix 10:49; CI pending, OK 11:07. The scorecard was right (as in #1063). The cause: tools/board is a protected path, so it can never self-merge, and each manager round trip costs 1-2 h. Nothing told the worker at preflight. `tools/grade-worker-pr --preflight` now warns when the review would make the PR wait for the manager (guard_files() in tools/review-worker-pr: a tier S path or a merge tool; tier P alone, such as a process doc, does not warn; a checker error warns) and the body does not start with "Protected path:" (the line the sweep asks for).

Check: `tests/test_grade_worker_pr_protected.sh`.
