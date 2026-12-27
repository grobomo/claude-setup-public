# 0094: Now cards leave only after a 30-minute grace period (#968)
<!-- Index: 0094: Now cards leave after a 30-minute grace period (#968) || proposed -->

Status: superseded by [0124](0124-assignment-has-one-writer.md) (#3402 backlog sweep; in part where the newer record says so); was proposed.

The card asked for number 0093; `tools/next-wiki-number` gave 0094 (0093 is taken by an open PR, #674).

## Context
Now mirrors the fresh task lines (#219). `board sync-now` (run by every `tools/doing`) and `board focus` sent every other Now card back to Queued at once, so each switch of focus by the manager or a worker moved two cards. `tools/report-card-flow` (manager, 2026-12-16) counted 3460 flaps (A->B->A within 30 min) in 7 days, rising: about 450/day from 12-11, 756 on 12-15; 1951 Queued->Now and 1071 Now->Queued. Example: #867 went Queued->Now->Queued 4 times in 80 min. The count itself was too high: it counted all history, not only the window.

## Options
1. Status quo: Now is exact, the board flaps.
2. Debounce the task lines (a line counts as fresh for longer). Fails: it would also pull cards INTO Now late and change the one Now rule other tools share (record-claude-status.py --now, check-status-now).
3. A grace period on the way OUT of Now only: sync-now / focus move a Now card out only after its task line has been gone for NOW_GRACE_MIN (30) minutes.

## Choice
Option 3 (manager's decision on #968). `tools/board` keeps a local file (`board-now-gone.json` in the state dir, env BOARD_GONE) with the time each Now card's line was first seen gone. A card whose line comes back inside the grace stays in Now with no moves; after the grace, the next sync-now moves it as before (Queued, or back to Verify/Parked, #132). NOW_GRACE_MIN=0 restores the old behaviour.

Moves that end work stay immediate: `board move` (Verify, Done, Waiting on user, Parked), `board verify`, and the router's release (#917), which all go through `board move`, not focus.

`tools/report-card-flow` now counts a flap only when the undoing move is inside the window (`since`), like its other numbers.

## Why
Entering Now stays instant (the board shows new work at once); only leaving is delayed, which is where the flaps came from: a focus switch and back within minutes now writes nothing. 30 min equals the flap window of report-card-flow, so a card can no longer flap by that definition through sync-now.

## Consequences
- Now can show a card for up to ~45 min after its line is gone (30 grace + up to 15 min until the next sync). The `status-now` health check now passes 3600 s (was 1800) so this is not an alarm; the board-matches-work stop rule has an exception for a card whose line is already cleared.
- The gone-times file is local and best effort: lost, a card just gets a fresh 30 minutes.
- Check after deploy: report-card-flow flaps/day should drop well below 100.
