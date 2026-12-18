# Lesson: fetch PR heads with a leading +, or a force-pushed PR leaves a stale ref (#1447)
Topics: shell-and-scripts board-and-github

`git fetch origin pull/N/head:refs/remotes/pr/N` refuses a non-fast-forward update. After a force-push the fetch prints "rejected" and keeps the old ref, so a review reads stale code. Use `+pull/N/head:refs/remotes/pr/N`; the + allows the forced update (git-fetch(1), "<refspec>").

Check: `git rev-parse refs/remotes/pr/N` equals the PR's headRefOid from `gh pr view N --json headRefOid`.
