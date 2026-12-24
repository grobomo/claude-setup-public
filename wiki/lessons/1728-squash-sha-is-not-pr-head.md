# Lesson: a squash merge gives main a new sha, so a deploy check must look for the merge commit, not the PR head (#2733)
Topics: board-and-github deploy-and-services

PR 2398's head was 57582f338 and it merged as 07db3be4d. Squash merge writes one new commit on main; the PR's own commits never reach main (`git merge-base --is-ancestor 57582f338 origin/main` exits 1). A deploy check that waits for the PR head sha on main would wait forever.

Check: get the sha main really got with `gh pr view N --json mergeCommit` (field `mergeCommit.oid`), and test that one, e.g. `git merge-base --is-ancestor SHA origin/main`.
