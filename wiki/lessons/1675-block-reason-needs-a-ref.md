# Lesson: a writer must refuse what its reader cannot parse (#1675)
Topics: board-and-github workers

#1661 and #1670 were blocked with "Blocked: 1666" (a bare number). `unblock-cards` reads only `#N` or `PR N`, so it found no blocker and the cards stayed blocked after #1666 merged.

Rule: when one tool writes a note another tool parses, the writer checks the note with the reader's own pattern (shared in `tools/block_refs.py`, not a copy) and refuses or fixes it at write time. `board block` now rewrites bare digits to "waits on #N", refuses a reason with no ref (rc 2), and takes `--manual` for a user wait. Test: `tests/test_board_block_ref.sh` runs `refs()` on every note it posts.
