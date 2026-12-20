# 0020: router crashed on an empty usage percent
<!-- Index: RCA 0020: router crashed on an empty usage percent -->

Found: 2026-12-13 22:00 CST, by me (claude2 and claude3 idle while their PRs needed fixes).

## Symptom
Every router tick from 21:53 to 22:00 CST failed: `ValueError: could not convert string to float: ''` in `limits_high` (tools/route-cards-to-workers). No worker got a fix run or a card for 8 minutes.

## Cause chain (5 whys)
1. Why the crash? The newest row of usage-limits.csv was `T,,50.0,R`: the 5-hour percent was empty.
2. Why empty? The 5-hour window had just reset; the status line got no `five_hour` value and writes an empty field on purpose (modules/claude/usage/show-claude-statusline.py).
3. Why did the router not cope? `limits_high` called `float()` on the last row without a check. The two other readers (report-claude-usage.py, serve-comms-app.py) already skip empty fields.
4. Why did tests miss it? The router tests only wrote full rows.

## Fix
`limits_high` drops rows whose percents do not parse and uses the last good row (still subject to the freshness limit).

## Prevention
Test A9b in tests/test_route_cards_to_workers.sh: a good row then an empty-percent row; the router must not crash and must use the good row. Mutation (accept any text as a number) fails A9b.
