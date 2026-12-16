# Lesson: when you close a gap in a workflow, also sweep the items that already fell through it (#678)

#593 made `board move N Verify` write a QA watch row, so new cards could no longer miss the auto-close of #167. But 38 cards had moved to Verify before that (or in the GitHub app) and still had no row: the fix stopped new leaks and left the old ones sitting in Verify for days, shown as stale in every review. #678 adds `board qa-backfill`, a one-time (and safe to repeat) sweep that gives each of them a watch row, and posts test steps only where the card has none.

Two rules from this:
- A gate fix needs a backfill step for the backlog. Ask "which items already passed the broken gate?" in the same card.
- Make the backfill idempotent (a second run does nothing) and give it `--dry-run`, so the person running it live can read the list first.

Gotcha in the tests: the shared fake secretary wrote its log with `>`, so two posts looked like one. A mutation (always post) survived until the fake appended (`>>`). A fake that counts calls must append.

Check: `board qa-backfill --dry-run` lists the cards; run it twice live and the second run prints `qa-backfill: 0 card(s)`. Sources: #167, #593, #678.
