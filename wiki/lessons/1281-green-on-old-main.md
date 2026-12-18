# Lesson: a PR that was green on an old main must be refreshed before it merges (#1281)
Topics: workers testing

On 2026-12-17 PR 999 (#1255) made a `Topics:` line required in every lesson and merged. One minute later the sweep merged PR 1011 (#1270), green on the old base, which added a lesson without one. Main went red (`tools/build-wiki-topics.py --check`, 2 findings). Each PR was right alone; the pair was wrong, and no CI run ever saw both.

- GitHub branch protection "Require branches to be up to date before merging" does this server side, but needs a manual "Update branch" click per PR, or it blocks until someone does. It also covers the manager's PRs and hand merges the same way. We chose the check in our own merge tools instead: the sweep sees the whole queue, refreshes the PR itself with `gh pr update-branch` and merges on a later tick. The cost is the same either way: one CI run per PR per main move, so a queue of N green PRs merges one per CI round (7-20 min each).
- The check is the compare API `behind_by` of main...PR head: more than 0 means the CI result is for an old main. Only a PR that would otherwise merge is refreshed, so a PR that waits for the manager keeps its `.ok` (a refresh gives a new head and voids it). `tools/hand-merge-pr` refuses and tells the manager to refresh, for the same reason.
- If the compare cannot be read, wait a tick: fail closed.

Check: `bash tests/test_route_merge_green_prs.sh` and `bash tests/test_hand_merge_pr.sh` (cases "#1281").
