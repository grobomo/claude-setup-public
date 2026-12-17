# Lesson: search the board before filing a card

On 2026-12-17 the manager filed #1098 (root `du` to find hidden disk use) while #749 already had the same read-only measure queued as `wiki/queue/749.steps`. The duplicate was closed within minutes.

- Before `board add`, run `gh issue list -R grobomo/claude-comms --search "WORDS"` and `ls wiki/queue/`.
- A steps file on main means the work is waiting on gsu; check that its card sits in "Pending approval" (#1099), or the user never sees it.
