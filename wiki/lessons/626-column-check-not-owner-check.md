# Lesson: a column check is not an ownership check (#626)

The manager's task line named a card that was in Now, so the column check passed. But a worker's task line already held that card, so the app found no Manager Now card.

Rule: when a rule says "my card must be in state S", also check who holds it. Ask "is it mine, and is nobody else on it?" A state check alone lets two agents claim one card.

Check: modules/claude/continuous-work/tests/test_task_line_now_626.sh section R5 (a card held by another agent is refused; the agent's own line still passes).
