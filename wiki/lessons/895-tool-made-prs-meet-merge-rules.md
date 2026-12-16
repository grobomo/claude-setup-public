# Lesson: a tool that opens PRs must meet the merge tool's rules (#895)

`tools/approval-queue` opened retire-steps PRs with no card in the title and no protected-path opener. `tools/hand-merge-pr` refused them, and PR 599 sat green for 6 hours (2026-12-16).

- When one tool makes input for another, test the output against the consumer's rules (title format, body opener).
- A green PR that nobody merges is a stuck pipe: check why before waiting longer.
Check: `bash tests/test_approval_queue.sh` test 8c.
