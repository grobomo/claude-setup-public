# Lesson: a check that compares two copies of one fact needs a grace as long as the sync between them (#522)

The `status-now` health check compares the Claudes' task lines with the board's Now column. Task lines change at once; Now follows them only when `board sync-now` runs (tools/doing, and wake-idle-claude.sh at most every 15 min). A strict compare would fail every time a Claude went idle less than 15 min before the check: a false P1 card. The fix used the same rule twice: `now_numbers(now)` for "fresh" and `now_numbers(now - GRACE)` for "fresh within the grace", so no freshness logic was copied. Only the lagging direction (a card left in Now) gets the grace; a task line missing from Now gets none, because tools/doing syncs right away.

Check: for any "A must match B" check, ask how B is kept in sync with A and how late it can be; put that number in the check as a named grace, with a test just under and just over it.
