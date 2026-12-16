# Lesson: a reader with a timeout must be able to show an old copy, never an empty line (#792)

A cold board read refetched every card (about 780, most of them Done), took 12 s, and the session start hook (10 s timeout) printed "Board: could not read it ()": an empty reason, because `timeout` kills the command silently. A cache that is deleted when it expires (and on every card change) leaves a slow reader nothing to fall back on.

What helps:
- Keep the last copy when it goes stale (mark it old, do not delete it) and store when it was saved.
- A reader with a deadline sets `BOARD_STALE_OK=1`: the board starts the refresh in its own session, waits `BOARD_STALE_WAIT` (4 s), and if it is not done shows the old copy with a first line "(copy N min old)". The refresh goes on and saves the copy for the next reader.
- Every failure message must say something even when the command printed nothing.

Not solved here: with no copy at all (first ever read) the fetch is still slow, and the fetch still grows with the number of Done cards. The next step is a lighter query for non-open cards; measure it first (needs a token that can read the project).

Check: `bash tests/test_board_list_cache.sh` (SW1 to SW4 use a fake gh that sleeps).
