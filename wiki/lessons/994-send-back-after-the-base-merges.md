# Lesson: send a PR back for a rebase only after the PR it depends on has merged (#994)

PR 755 (#994) had to wait for PR 756 (#1003), which changed the same block in `tools/file-standing-card`. The manager sent 755 back with "rebase after 756". The router starts a fix run on every send-back right away, and the run fetches main when it starts (`tools/route-start`, fix prompt). 756 had not merged yet, so the worker rebased onto the old main (merge base fc5cfb3c). The new head still had the backlog.md write that 756 removed, and it conflicted again. That cost one extra fix run.

The worker did nothing wrong. A send-back means "start now", not "start after X". To make a PR wait, approve or send back nothing until X merges, then send it back.

Check: before a rebase send-back, `git merge-base origin/main PR_HEAD` on the next head must equal the current main. After X merges, `gh pr view X --json state` says MERGED.
