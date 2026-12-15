# Lesson: a shared append-only file conflicts on GitHub; split it into one file per entry (#489)

`merge=union` only helps where git itself merges (local rebase). GitHub's PR page does its own merge and shows CONFLICTING anyway. If many PRs add a line to the same file, give each its own file in a directory and have the reader glob it.

Check: when you split, run the reader's `--list` over every key before and after and diff the sorted output (here 140 commands, identical). Mutation: make the runner skip the directory; the new dir tests fail.

Gotcha: `git checkout -- FILE` for a mutation restore reverts uncommitted real edits too. `git add` first, then mutate.

Source: PR 286 conflicts on 2026-12-14; gitattributes(5).
