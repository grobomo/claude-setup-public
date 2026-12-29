# Lesson: a second review of the same commit must start from the first review's open findings, not from zero (#4030)
Topics: workers testing

What happened: PR 3616 head 9d0a413 got two automatic reviews 14 minutes apart (a PR body edit gives a new review file, #635). The first asked to deploy the remotes before merging; the second, of the same code, saw nothing blocking, wrote the .ok, and the sweep merged. Remote starts then broke.

Why: each review was a fresh model call with no memory. A stateless judge that runs again on the same input can give a different answer, and the last answer won. "Newest review wins" quietly turns a blocking finding into a coin toss.

Rule: when a check can run more than once on the same thing, feed it the earlier open findings and make it close each one with evidence. Fail closed: a finding the model skips, misnames, or marks resolved without evidence stays open, and an open one blocks the approval in code, not in the prompt.

How to check: tests/test_review_worker_pr_earlier.sh case E1 (same head, model says no findings -> verdict changes, no .ok); tools/run-mutation turning the gate off fails it.
