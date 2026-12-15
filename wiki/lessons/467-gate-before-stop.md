# Lesson: a mode that stops workers must check that its replacement work can start first (#467)

P0 mode stopped every worker the moment STATE/P0 existed, but the hand-out step needs worker-ok on the P0 card. #463 was made P0 without the label, so the router freed all 3 workers and then had nothing it was allowed to give them: about 6 minutes of idle until the manager added the label. Each step was correct on its own; the bug was that the "stop" gate and the "start" gate read different conditions.

Fix: P0 mode now waits ("P0 pending", normal routing) until the same condition the hand-out step uses is true (worker-ok on N or a p0-of-N card).

Check: for any "stop A, then start B" rule, write a test where B is not startable and assert A is not stopped (tests Z19-Z20 in tests/test_route_cards_to_workers.sh).
