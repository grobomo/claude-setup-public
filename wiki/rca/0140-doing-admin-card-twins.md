# RCA 0140: tools/doing made twin admin cards when board ensure was slow
<!-- Index: RCA 0140: doing admin card twins || #4599, part of #1728 -->

## Symptom
tools/doing made a second Manager admin card for one day when board ensure was slow, and a slow call left the task line blank or titled admin TEXT

## Timeline
- Found 2026-12-31, planner draft dl-226291f9, card #4599 (part of #1728).
- Before: tools/doing ran `timeout 20 board ensure` for the day's admin card on every manager call with no card number.

## Cause chain (5 whys)
1. Why two admin cards for one day? `board ensure` was killed by the 20 s timeout after it had made the issue but before (or while) the board item was added; ensure finds cards through board items, so the next call saw no card and made another issue.
2. Why was the kill there? The call sits on the path of every task-line write and must not block.
3. Why a blank line or "admin TEXT" card? When the capped ensure printed nothing, T stayed "" or "admin TEXT"; "" cleared the line, and "admin TEXT" fell to the plain branch below, which runs `board ensure "admin TEXT"` and files a card with that title.
4. Why was nothing remembered? The day's card number was never kept: every call asked the board again.
5. Why not caught? No test used an ensure slower than the cap.

## Why tests missed it
tests/test_doing_sync_timeout.sh only faked a slow sync-now. No fake board had a slow ensure.

## Why nobody noticed sooner (missing alarm?)
Twins sit in Queued/Now as ordinary cards; nothing counts admin cards per day. Cleaning the extra issues made before the fix is not done here (no tool checked; the manager closes them by hand).

## Fix
tools/doing (change kept to this file; tools/board untouched):
- STATE_DIR/admin-card-YYYY-MM-DD holds the day's card number; it is read before any board call.
- Unknown number: one background job (no kill, a mkdir lock so a second call starts none) looks for an open issue with the title in the board repo and puts it on the board with `board adopt`, else runs `board ensure`; it writes the number to the file when done, then logs the text and runs admin-close.
- While unknown, the call keeps the current task line and exits 0: it never clears the line and never reaches the plain ensure branch.
- Tests: tests/test_doing_sync_timeout.sh cases 7, 7a-7c, 8 and 9; the mutant that puts `timeout 20` back around ensure fails case 7.

## Prevention
The state file makes the number sticky for the day; the lock stops parallel ensures. Open: closing earlier twins (manager, by hand).
