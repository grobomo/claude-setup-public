# Lesson: gh api and gh pr view name file changes differently

On 2026-12-17 the hand merge of PR 888, which deleted four steps files, moved #964, #1043 and #1088 to "Pending approval". `tools/steps-to-pending` skipped removed files by checking `status == "removed"`, which is the field `gh api .../pulls/N/files` returns. Without `-R` it calls `gh pr view --json files`, which returns `changeType: "DELETED"` and has no `status` field, so every deleted file counted as added. The tests only faked the `gh api` path.

- When code reads two gh output shapes, test both shapes, not just the one the tests already fake.
- Check a field name against real output (`gh pr view N --json files`) before filtering on it.
