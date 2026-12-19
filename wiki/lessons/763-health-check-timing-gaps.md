# Lesson: a health check that compares two systems needs a grace for hand-offs and for waiting states (#763)
Topics: testing deploy-and-services

status-now (#522) compared task lines with the board and failed twice on true states: a worker had just taken a card (board move not landed yet), and a manager card sat in Now while its open PR waited for review. Both re-filed #763 every 3 h.

- A mismatch that lasts seconds is a hand-off, not a fault: give the check a window (10 min, from routes.db "started") before it fails.
- A "waiting" exception must not depend on a bookkeeping row that only one kind of card has (routes.db): an open PR titled "#N" or "(part of #N)" is the same fact for manager cards.
- Keep one test per rule and one for the real failure (stale line, no PR, still fails), and make the tests never call the real gh.
