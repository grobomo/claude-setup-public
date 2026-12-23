# Lesson: before adding a page limit to a feed, find every caller that reads it from the start, and make it page (#2352)
Topics: hub testing

GET /events had no cap. Adding a default limit of 100 was a one-line change, but `modules/clock/tick.py` read `/events?after=0` once and expected every `deadline.created` event; with the cap it would quietly miss deadlines past the first 100. Cursor followers (shim, heartbeat, responder) were fine: they move `after` forward each call.

- Grep every caller of the route before changing its answer size.
- A reader that wants all of it loops: next `after` = last id, stop on a short page (a fake that ignores `after` then still ends).
