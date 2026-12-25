# Lesson: emit card events from the one function every move passes through, guarded (#2902)
Topics: testing

tools/board move, block and add now call a best-effort master_log helper (part cards: card.moved, card.blocked, card.opened). Emit after the write succeeded and only on a real change (was != name), so a re-set of the same column adds no noise. A subprocess with a broad except keeps a missing or failing logger from changing output or exit code; BOARD_ORIGIN=masterlog sets ev origin=masterlog for the feedback guard. Test with a fake gh, a missing command and one that exits 3, and mutate the except.
