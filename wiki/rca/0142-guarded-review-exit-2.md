# RCA: The auto reviewer's CI lookup ran gh pr view with no -R from the ro...
<!-- Index: RCA: The auto reviewer's CI lookup ran gh pr view with no -R from the ro... || #4598 -->

## Symptom
The auto reviewer's CI lookup ran gh pr view with no -R from the router cwd (not a git repo), so every guarded review died with exit 2 and no reason was kept

## Timeline
#4369 let the auto reviewer review guarded PRs; its CI lookup (ci_results) was new. Guarded PRs 3890 and 3980 got no review file (card #4598).

## Cause chain (5 whys)
1. No verdict file: the reviewer exited 2. 2. gh pr view in ci_results had no -R. 3. The router cwd is not a git repo, so gh cannot find the repo. 4. The other gh calls in the file pass -R; the new one was missed. 5. The lint only matched the shell form, not the Python helper gh("pr", "view", ...); and exit 2 printed its reason to a stream nobody kept.

## Why tests missed it
The fake gh accepted a pr view without -R, and the test ran inside a repo.

## Why nobody noticed sooner (missing alarm?)
Exit 2 means "retry later" and left no trace, so a permanent failure looked like a transient one.

## Fix
ci_results takes the repo and passes -R. An exit 2 with a known head writes REVIEW_DIR/pr-N-HEAD12.retry (one line). The lint matches the helper form and lets a PR URL through. The test fake fails a pr view without -R and runs outside a repo.

## Prevention
tests/test_route_pr_files_repo.sh covers the lint; tests/test_review_worker_pr_verdict.sh covers -R and the .retry line. Open: collect-deploy-evidence is allow-listed because its cwd is unverified.
