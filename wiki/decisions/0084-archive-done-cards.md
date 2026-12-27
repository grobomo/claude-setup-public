# 0084: archive Done cards older than 2 days (#802, part of #792)
<!-- Index: 0084: archive Done cards older than 2 days (#802) || proposed -->

Status: accepted 2026-12-26 (#3402 backlog sweep: main implements it, tools/board:86); was proposed 2026-12-16 (claude3, card #802); the decision itself is the manager's, made on the card.

## Context
A cold `board cards-json` took 12-19 s on the live board (788 cards, 8 pages of 100): Verify 466 (open), Done 289 (closed), others 33. Callers with a timeout (start hook, status line) waited or fell back to an old copy (#792). The cost is the page count, and most pages are old Done cards nobody reads.

## Options
1. Cache harder (#669, #751, #792 did this). A cold read still costs the full fetch.
2. Delete old Done cards. Irreversible; rejected.
3. Archive old Done cards. GitHub docs (the Projects reference): `ProjectV2.items` takes `archivedStates`, default `[NOT_ARCHIVED]`, so archived items are skipped by default; `archiveProjectV2Item` / `unarchiveProjectV2Item` take `projectId` and `itemId`; an archived item keeps its fields and can be restored.

## Choice
Option 3. `board archive-done [--days N] [--dry-run]` (default 2 days) archives every card whose Status is Done, whose issue is CLOSED and whose card `updatedAt` is older than N days. It prints the count and exits 1 if any archive call failed. Never deletes.

- Readers: every `board` read keeps the default (not archived) and gets shorter. `tools/` has no other project reader: the other tools call `board list` / `cards-json`, so they need nothing. These board commands look at the archive as well, through `Board.find` (`archivedStates:[ARCHIVED,NOT_ARCHIVED]`): `move`, `answered` (the card is restored first, so a reopened or answered old card comes back to a column) and `adopt` (an archived card counts as "already on the board", not restored). `ensure` (dedupe) matches only OPEN cards and archived cards are all closed, so it needs no archive read. `lint` and `news` need only live cards.
- Not hidden from the user: the comms app lists Done from the issues API, and the receptionist shows the last 20 Done lines (manager check, card #802).
- Runs daily from a NEW user timer, `archive-done-cards.timer` (installed by `install-continuous-work.sh`), not an existing one: none of the existing timers is about the board, and a failure then shows as its own unit. A run at boot + 15 min, then every day.

## Why
The page count falls with the archive, so the cold read gets shorter whatever the cache does, and it can be undone (unarchive), unlike a delete.

## Undo
`unarchiveProjectV2Item` by hand, or `board move N STATUS` (restores first). Remove the timer with `install-continuous-work.sh undo`.

## Open
Live check after merge (manager): `board archive-done --dry-run`, the real run, then a cold `BOARD_CARDS_TTL=0 board cards-json`; target under 8 s. Verify (466 open cards) stays at about 5 pages by itself, so if 8 s is missed that column is next.
