# Lesson: a PR body lists every changed file and pastes the full-test result (#4787)
Topics: testing

Review of #4236 failed on a stat that omitted a changed test, and on no proof that run-local-tests passed. Run tools/grade-worker-pr --fix-stat and paste the run-local-tests result into the body.
