# Lesson: a parked card is held by one filter at the pool, not by each start path (#3894)
Topics: workers board-and-github

Context: #151 was parked by the user in Waiting on user on 2026-12-12, left that column on 2026-12-26 (board status changes 15:10Z and 23:02Z), got worker-ok and a P0 borrow (decision 0254) started it on 2026-12-28.

Finding: the mover was the sweep-needs-you auto-queue (#1111). It logged "#151 Waiting -> Queued (no open ask)" on 2026-12-26 17:02 CST, so the card left Waiting on user although the user had parked it. Its fix is delegate dl-f8b03cdf. (Guesses of "by hand or the board sync" were wrong: read the log of the tool that moves cards before guessing.)

Fix: the router's pool already required status Queued, so a card still in Waiting on user never starts. What was missing: a card the user parks with a reminder (secretary remind) but that sits in Queued. `pool()` now drops cards with an open secretary reminder (kind reminder, status waiting). Route, borrow and overflow all pick from that one pool, so one filter covers all three; each tick logs one skip line per parked worker-ok card.

Rule: put a "never start" rule in the shared pool, not in each start path; then a new start path (like borrow or overflow) inherits it. Prove it with a mutation that drops the filter.

Follow-up (#3938): `open_reminders()` also compares the reminder's repo with the board repo, so a reminder on a same-numbered issue in another repo does not hold a card. Rows with no repo (old queues) still count.
