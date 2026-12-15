# Lesson: a plain `board move N Verify` skipped the QA watch row (#593)

Cards moved to Verify with a plain `board move` never got a watch row, so qa-close never saw them and they sat unwatched. `board move` now writes the watch row, and board lint flags any Verify card without one. When two paths reach the same state, put the side effect in the shared path, and add a lint that catches the gap.

Check: `tools/board lint` lists a Verify card with no watch row; `board move N Verify` then clears it.
