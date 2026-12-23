# Lesson: to alert on "entered state X", diff a snapshot instead of hooking every mover (#2256)
Topics: comms-app

Keep the set of cards in X; each tick, new = now - known. Gotchas: the first run must seed without alerting, an unreadable source must change nothing (else everything looks "new" later), and a card that leaves then returns is a new entry.
