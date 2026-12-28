# Lesson: dedupe a re-file by the thing being filed (the title), not by the row that asked for it (#3792)
Topics: workers

The twin re-file kept one state row per p0 head. Two heads that refused the same draft title gave two rows, and one "not-twin" answer filed the card twice. The fix keys on a normalized title (case, spaces, a leading "N: " counter) in three places: the save (one row per title), the p0 ask (no second item for a kept title) and the file step (once per pass, never when an open card already has it).

How to check: tests/test_route_twin_refile.sh cases D1-D4b; each dedupe has a mutation that fails one of them.
