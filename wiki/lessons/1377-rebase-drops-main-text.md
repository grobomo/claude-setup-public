# Lesson: a force-pushed PR keeps its code but can silently drop main's text; re-check it after every rebase (#1377)
Topics: workers board-and-github

PR 1032 was OK'd, then rebased by its worker. Its own commits were unchanged, so it looked safe to merge. But the conflict fix in README and the dependencies page kept the PR's old lines: it deleted main's newer credential_intake.py bullet and a "UX walker" note, and said intake was "Not built yet". An .ok on the old head would have merged that loss.

Check: when an OK'd PR's head moved, run `git merge-base --is-ancestor OK NEW`. If not an ancestor (force-push), run `git range-diff origin/main...OK origin/main...NEW` for the PR's own commits, AND read `git diff origin/main...NEW` for every file that conflicted, looking for removed lines that main added. Only main merges since OK (`git log --no-merges OK..NEW ^origin/main` empty) needs no re-review.
