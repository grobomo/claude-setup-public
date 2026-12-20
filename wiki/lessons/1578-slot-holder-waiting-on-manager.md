# Lesson: a shared slot needs a time limit and an alarm for a holder that waits on a human (#1578)
Topics: workers shell-and-scripts

A lock is only safe if its holder can always finish. PR 1130 held the refresh slot while it waited for a manager review, so PR 1331 waited behind it and nobody knew.
- **Lesson:** free a slot when it is old and nothing runs on the holder (here 15 min, no CI), and log why.
- **Lesson:** when a waiter sees a green holder that cannot merge, tell a human at once, naming both; alert once per head (a marker in the slot record), or every retry makes a new item.
- Source: #1420, #1563.
