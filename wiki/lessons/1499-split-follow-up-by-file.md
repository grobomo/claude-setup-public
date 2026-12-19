# Lesson: split a follow-up card by file instead of blocking it behind a backlogged PR (#1499)
Topics: workers board-and-github

On 2026-12-18 the follow-up to PR 1204 (#1490) touched some of the same files as 1204. Blocking the whole card on 1204 would have left claude6 idle on p0-standby while about 50 approved PRs waited to merge. Instead the spec was split: part 1 changes only files outside 1204's diff (checked with `gh pr view N --json files`), and part 2 waits for 1204 to merge. The worker is told not to stack PRs.

- Block a card on an open PR only for the part that overlaps it. List the PR's files first.
- When merges are slow, a full block costs a worker; a file split costs one extra line in the spec.

Check: `gh pr view N --json files -q '.files[].path'` for the blocking PR, then compare it with the files the spec lists.
