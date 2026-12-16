# Lesson: clear the Agent when a card goes back to Queued (#752)

**Lesson:** when sync-now moves a card back to Queued, clear its Agent field. A stale Agent makes the router think the card is taken, so other workers skip it.

- Not every status clears it: Verify and Parked keep the Agent, because that worker's PR may still be in review.
- Test both sides (Queued clears, Verify keeps), or a blanket "always clear" change passes unnoticed.
- Check: `bash tests/test_board.sh` (tests 34r, 34s).
