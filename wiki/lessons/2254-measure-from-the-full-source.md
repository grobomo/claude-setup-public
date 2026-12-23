# Lesson: measure an event from the table that holds every case, not a log that holds a subset (#2254)
Topics: testing workers

The reply metric read msg_in from the routed log, which lists only items handed to a worker, so the live count was n=0. Every user message is an `items` row: deriving msg_in there gives the full sample. Test it with a fixture that has no routed log at all, so a subset source fails the test.
