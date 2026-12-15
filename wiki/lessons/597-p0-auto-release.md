# Lesson: a mode that needs a human to end it must also end itself (#597)

P0 mode held workers in p0-standby after every p0-of-450 sub-card reached Verify, until the manager removed STATE/P0 by hand (#595). The router now treats P0 as over when sub-cards exist, none is Queued or Now, and no P0 route row is running or in review: it routes normally and queues one secretary alert (marker STATE/P0-alert, per P0 card + when). A worker in p0-standby for STARVE_MIN minutes raises the same alert, because the no-cards starve clock skips p0-standby (#555).

Gotchas: "no sub-cards yet" must not count as done (the plan may not be split yet); queue the alert first and write the marker after, so a down secretary retries next tick; dry-run writes nothing.

Check: tests/test_route_cards_to_workers.sh cases R1-R13.
