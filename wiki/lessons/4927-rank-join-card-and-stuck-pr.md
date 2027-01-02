# Lesson: a card that names PRs stuck for hours must rank by what it unblocks, not by its own prio (#4927)
Topics: board-and-github workers

The router sorted Queued cards by prio only, so a fix card for four stuck PRs sat 25th. tools/blocker_prio.py now joins card text with open P0 PR age (over 4 h gives prio 1 for the tick). Read card text only when some P0 PR is stuck, so the cost stays zero on a calm board.
Check: tests/test_blocker_prio.sh and ROUTE_TEST_ONLY=blocker bash tests/test_route_cards_to_workers.sh.
