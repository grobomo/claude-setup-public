# Lesson: a parked card is held by one filter at the pool, not by each start path (#3894)
Topics: workers board-and-github

Context: #151 was parked by the user in Waiting on user on 2026-12-12, left that column on 2026-12-26 (board status changes 15:10Z and 23:02Z), got worker-ok and a P0 borrow (decision 0254) started it on 2026-12-28.

Finding (step 1 of the card): not found from a worker host. This host's state dir has no router, board-sync or secretary rows for #151 (a read-only `grep -rlE '#151([^0-9]|$)'` over the state dir found nothing); those logs live on the manager host. In the code, the router only moves Now cards back to Queued (now-orphan sweep, cut-off runs, stops), and approval-queue moves Pending approval cards; no tool here moves a Waiting on user card. So the move was most likely by hand or by the board sync on the manager host: the manager should check that host's board-sync log for 2026-12-26 15:10Z and 23:02Z.

Fix: the router's pool already required status Queued, so a card still in Waiting on user never starts. What was missing: a card the user parks with a reminder (secretary remind) but that sits in Queued. `pool()` now drops cards with an open secretary reminder (kind reminder, status waiting). Route, borrow and overflow all pick from that one pool, so one filter covers all three; each tick logs one skip line per parked worker-ok card.

Rule: put a "never start" rule in the shared pool, not in each start path; then a new start path (like borrow or overflow) inherits it. Prove it with a mutation that drops the filter.
