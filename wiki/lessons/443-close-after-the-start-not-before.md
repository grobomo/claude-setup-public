# Lesson: 443 - close a queue item after the work starts, not before

When a step both reads and closes items (`secretary answers`), a failure later in the same flow loses them. Split it: peek (read only, print the ids), start the run, then close those exact ids. If the close fails, the items stay and the next wake gives them again: twice beats lost.

Gotchas: (1) close by id, not "everything now": an item that arrived between peek and close was never shown. (2) A filter must apply to both the read and the close (`--card N`), or one worker with two cards loses the other card's items. (3) Test the failure path on purpose: make the start fail (bad `ROUTE_PROC`) and assert no close call was logged.
