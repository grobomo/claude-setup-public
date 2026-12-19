# Lesson: every tool that runs gh pr update-branch must share the one refresh slot (#1563)
Topics: workers shell-and-scripts

The sweep kept a one-at-a-time refresh slot (#1357), but hand-merge-pr updated every behind PR itself. A manager loop over about 20 PRs restarted about 5 workflows each after every merge: 2500 CI runs in a day, merges stalled for everyone.

The slot now lives in tools/refresh_slot.py, imported by both tools. The sweep saves its state file whole, so its save() adopts a newer slot written meanwhile by hand-merge-pr; otherwise it would erase the slot.

Check: grep for `update-branch` in tools/; each call must be preceded by a slot check.
