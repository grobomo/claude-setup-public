# Lesson: a board command that reads the whole board must use the shared cards copy (#853)

`board lint` called `b.items()`, a fresh full read of every card, and ran a pairwise title compare (difflib on every pair) with the titles re-normalised each time. On the live board it ran over 20 s (10 s of CPU), so the daily lint never finished. Fix: read `cached_items()` (the #669 copy), run the Waiting-card ask lookups 8 at a time, and skip pairs with the cheap `real_quick_ratio` / `quick_ratio` bounds before `ratio()`.

Check: any new board command that needs every card calls `cached_items()`, not `items()`; test it on a fake 300-card board with a counted fake gh and a time limit (tests/test_board_lint_fast.sh). Do not raise a timeout to hide slow code. Note: this box has 1 CPU, so a fake gh written in Python costs about 40 ms per call; use a shell stub.
