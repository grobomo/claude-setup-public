# RCA: a short board read stopped all running routes and re-adopted 150 cards (#4770)
<!-- Index: RCA: short board read stopped routes || #4770, part of #4300 and #1728 -->

Written from the card text of #4770 (the planner draft file was not available to the worker).

## Symptom
One short board read at 09:15 CST stopped all six running routes and made the router adopt 150 cards that were already on the board.

## 5 whys
1. Why were routes stopped? check() treats a card absent from the list as gone and stops its route at once.
2. Why was the card absent? The board read ended early: a page said hasNextPage false while fewer cards than the board holds had come back.
3. Why did the reader accept it? items() and items_light() never compared the count with the board's totalCount.
4. Why were cards adopted? label_orphans() saw every labelled issue as missing from the list, and it marked a card done even when adopt printed "already on the board".
5. Why did nothing catch it? No test fed the reader or the router a list shorter than the board.

## Fix
- tools/board: ask for totalCount; a short light read falls back to a full read; a short full read is retried once, then exits 1 so callers keep the old view and no cache is written.
- Router check(): a running card absent from the list stops its route only on the second tick in a row (miss count). CLOSED still stops at once.
- label_orphans(): skipped when a running route's card is absent; "already on the board" is not marked done.
- tests/test_short_board_read.py, with mutation checks.
