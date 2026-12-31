# RCA: Pending approval cards pile up for days and the age check reads a stale cache
<!-- Index: RCA: Pending approval pile-up and stale age check || #4613 -->

## Symptom
10 open cards sat in Pending approval; the oldest (#2148) was dated 2026-12-22, 9 days. The board cache (gh-limit/cards-v2.json) the P0 approval-age check reads was 8 h old (card #4613, planner draft dl-1b3ce780, decision 0318).

## Cause chain (5 whys)
1. Why do cards pile up? Each one waits on a user approval (gsu run, deploy tap), and the user is away by design (calibration log 2026-12-28: no pushes, approvals wait silently).
2. Why did nothing shrink the pile? The P0 support watch (#4497) only flags the age; sorting each card into "no root needed / fixed root script / truly the user" is not built yet (a separate later card).
3. Why was the flag wrong? `approval()` in modules/claude/continuous-work/p0-support.py read cards-v2.json as is, with no age limit; the file is refreshed only when some other board command reads the project, so it can be hours old.
4. Why did age not match the wait? It counted from the row's `updated` (the project item's updatedAt): any field edit resets it, so it measures "last touched", not "moved into Pending approval".
5. Why did nothing catch it? The test (tests/test_p0_support.sh case 14) had only a fresh cache and one timestamp, so neither the cache age nor the move time was ever tested.

## Why the system let it happen
The watch was built "local files only, no gh" for speed, but no rule said how fresh the local file must be.

## Fix (#4613)
- `fresh_cards()`: a cache older than 1 h is re-read once with `tools/board cards-json` (60 s limit, `P0_BOARD_CMD` for tests); if that fails, no signal (never alarm on stale data).
- Age counts from `status_at` (the Status move) when the row has it, else `updated`.
- Tests 14b-14d; two mutations (drop status_at, skip refresh) are each caught.

## Still open
- tools/board does not yet write `status_at`: the GraphQL Status field value has an updatedAt that could fill it (follow-up card). Until then `updated` is used.
- Sorting the pending cards (see why 2) and one gsu steps file: separate card.
