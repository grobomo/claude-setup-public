# Lesson: the secretary DB already records replies and asks, so read it instead of adding emitters (#2159)
Topics: testing general

Before adding an event writer, look for a table that already has the time. `outbox.sent_at` gives the reply time; an ask row plus the next `items` row gives a user wait. Check that the key matches the other side (`outbox.item` = routed-log item ID), and test with a seeded DB so a wrong key fails.
**Lesson:** open another tool's DB with `mode=ro`; skip rows with NULL keys.
