# Lesson: a gate that reads only labels misses the router's own state (#1046)

On 2026-12-17 `tools/doing "#1042 ..."` claimed a card the router had already routed to claude4. The card carried the label manager (a hold), so the manager gate said 0 and moved it to Now. When the label came off, the router saw a card not in Now, dropped the route and never re-queued it: the worker sat idle.

The truth about "who holds this card" is the route row in routes.db, not the labels, which only say what the router may do next. The gate now reads the row (read-only, any state) before the label check, and the router logs an ERROR line when it drops a route because the manager took the card.

Check: `board is-open N --manager` exits 4 and prints "routed to WORKER" when routes.db has a row for N (tests/test_board.sh IO5).
