# Lesson: a title match is not enough to reuse a card; check its column (#598)

`board ensure "Deep GitHub review"` found the open card #444 by title, but #444 sat in Verify, waiting on a user test. sync-now keeps Verify cards out of Now (#380), so the status line named #444 while Now showed nothing (#583). A lookup that reuses an existing object must ask "is it in a state where it will do the job?", not only "does the name match?".

Fix: `ensure` skips cards in Verify, Parked, Waiting on user and Pending approval and makes a new Queued card. `board lint` now warns when a fresh task line names a card that is not in Now and has not changed for 2 minutes, so the next gap of this kind is visible.

Check: `tests/test_board.sh` E6 to E10.
