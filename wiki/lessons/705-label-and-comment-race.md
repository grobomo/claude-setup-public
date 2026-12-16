# Lesson: a label and a comment sent through different paths arrive in either order (#705)

On #703 the worker-ok label landed at 22:06:18, the router started the worker at 22:08:18, and the "Plan:" comment left the secretary outbox at 22:08:27. The worker's prompt said "There is no plan yet" and it solved a narrower problem. The label went straight to GitHub; the comment waited in the secretary's outbox queue. Nothing ordered the two.

Fix: before building the prompt, route-start reads the secretary DB (read-only) and, if the card has an unsent outbox row, exits 4 "waiting: outbox has a post for #N". The router already treats a failed start as "retry next tick". It fails open (missing or unreadable DB, or a row older than 30 min that is stuck, not in flight) so a broken queue never blocks work.

Check: when a trigger depends on data sent separately, ask "can the trigger fire before the data lands?" and make the consumer check for in-flight data. Source: tools/route-start (`outbox_wait`), tests/test_route_start_outbox.sh.
