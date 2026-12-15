# Lesson: priority beats a saved drag order (#542)

A saved order that ranks first lets one drag bury new urgent cards: after a drag, a new P0 sat below every dragged P3.

**Lesson:** when a user order and a priority both exist, make priority the first sort key and the user order the second: (prio, saved rank, pin, number). Refuse a drag across priorities, in the client and in the server.

**Lesson:** code the router imports for a UI feature must not be able to stop the router: wrap the import and use in try/except, fall back to the old sort, and log to stderr.
