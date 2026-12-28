# Lesson: a router dry run keeps a split row "running", so its own k fills the card cap and the dry tick files nothing unless the test raises ROUTE_CARD_CAP (#3598)
Topics: router testing

In `split_make`, `room` comes from `cap_left`, which counts a running split at its full k. A dry tick never marks the row done, so with the default cap (6) and k=6 the room is 0: the loop breaks before "would add". A dry-run test that only checks "nothing was posted" then passes for the wrong reason. Check that the log shows "would add" too, and set ROUTE_CARD_CAP higher for that case.
