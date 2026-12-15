# Lesson: when a rule lists columns, list all that mean "waiting" (#607)

focus() put a card back where it came from only for Verify and Parked (#132). Pending approval and Waiting on user were added later and nobody extended the list, so a card that waited on a gsu run fell to Queued and the Stop hook demanded work on it.

Rule: when a new column or status is added, grep the constants that list statuses (RESTORE_AFTER_FOCUS, SNAP_STATUSES, ENSURE_SKIP) and decide for each. Test every member of the list, not only the first one.

Gotcha: moving a card to Waiting on user needs an open `<!-- ask: -->` comment, so the test must post one first.

Check: `bash tests/test_board.sh` (34x lines); drop one name from the tuple and a 34x test fails.
