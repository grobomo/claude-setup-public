# Lesson: a hold rule must fail open (#877)

The router holds a Queued card whose Plan paths overlap a card in Now. No paths, a failed lookup, or no card in Now all mean no hold, so a card never starves. Test each of those, not only the overlap. Also add a card started in this tick to the in-memory Now set, or two overlapping cards start together.

Check: tests O3-O7 in tests/test_route_cards_to_workers.sh.
