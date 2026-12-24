# Lesson: reuse the board's own reader for "not a card" lists, never copy the list (#2653)
Topics: board

The manager audit flagged the login-alert issue as off-board. The fix is a read-only `board log-issues` that the audit calls, so one function (`log_issues`) owns the list. **Lesson:** a second copy of a list drifts; ask the owner through its CLI.
