# 0007: status line and Now card named different issues
<!-- Index: RCA 0007: status line and Now card named different issues -->

Found: 2026-12-10 CST, by the user (#132: "the
status line said issue #68 but the now group
only had #133").

## Symptom
The todo app's status line said #68; the Now
group on the board held #133.

## Cause chain (5 whys)
1. Why two numbers? Two sources: the status line
   is a phrase set by hand (tools/doing); the Now
   group is the board card, moved by the
   secretary (board focus).
2. Why did they drift? Switching tasks takes two
   commands; I ran one and forgot the other.
3. Why two commands? Each tool was built on its
   own (#87 focus, status line later); nothing
   tied them together.
4. Why not caught? No test compared the two
   views; each tool's tests saw only itself.
5. Side issue found while fixing: once
   tools/doing moves cards, every test that runs
   it would move live cards. Tests must swap in a
   fake board (BOARD_CMD).

## Fix
- `tools/doing "#N ..."` also runs
  `board focus N` (BOARD_CMD; empty = off;
  a board failure warns, never blocks).
- `secretary next` sets the phrase to
  "#N reading your comment" and focuses the card;
  the last `done` restores the earlier task and
  card.
- `board focus` sends a card back to Verify or
  Parked if it came from there, not to Queued
  (#142: QA cards were piling into Queued).

## Prevention
- Done: tests in test_record_claude_status.sh,
  test_secretary.sh (6b, 7b, 20a, 28c-d),
  test_secretary_repos.sh (3c), test_board.sh
  (34b-34f); every test that runs tools/doing
  uses a fake board. 17 mutants, all killed.
- Done: lesson "one command per switch" and
  "a new side effect: grep every caller's
  tests".
