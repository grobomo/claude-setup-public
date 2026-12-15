# Lesson: the merge sweep only merges worker branches; manager PRs must be hand-merged (#578)

A manager PR for lessons (branch `lessons-*`) went green and then sat unmerged for about 3 hours. The handoff said "the router merges it when green". That was wrong: route-merge-green-prs only picks up branches named `claudeN/CARD-*`. Any branch the manager makes by hand is never swept.

Fix: once a manager PR is green, merge it yourself. First run `gh pr diff N --name-only | tools/check-protected-paths`, then `gh pr merge N --squash --match-head-commit SHA`. The SHA pin stops a merge of a commit you did not review.

Check: after opening a manager PR, write "hand-merge when green" in the handoff, never "router merges".

Two more traps in the same hand merge (PR 389):
- The merge guard hook reads the command text before the shell runs it. Write `-R OWNER/REPO` literally; `-R "$PUBLIC_REPO"` is not expanded and gets blocked.
- Workers share the manager's GitHub account, so `gh pr review --approve` fails ("can not approve your own pull request"). Post the "Manager: OK" review with `--comment`, in its own command, before the merge.
