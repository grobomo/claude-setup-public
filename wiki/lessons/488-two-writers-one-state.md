# Lesson: two writers on one state must agree on who owns it (#488)

queue-check moved every Queued card with a merged PR to Verify. The router, for a card labeled worker-ok, treats a merged PR it has not seen as "flag and unlabel", and a seen one as "start a new run" (#333, #380). On 2026-12-14 queue-check moved #453 (a follow-up spec, worker-ok) to Verify before the router could start it, so the card never got its second run.

Rule: when two tools write the same state (card column), give each one a clear condition for ownership. Here the label is the signal: worker-ok means the router owns the card; queue-check only touches cards without it. After the router unlabels a finished card, queue-check moves it as before.

Check: tests/test_check_queued_cards.sh, the two "#488" tests. Revert the early `continue` on worker-ok and the first one fails.
