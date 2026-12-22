# 0033: a claude session that never ends
<!-- Index: RCA 0033: claude session runs past its limit, own pain signal (#1985) -->

Found: 2026-12-21, card #1985 (review of #1975). Fix: this card.

## Symptom
`tools/check-no-long-claude` finds a claude process older than 35 min. It raised `past_due` from rca.0029 (worker PR open too long), so the case went to the merger.

## Cause
No catalog entry matched a hung session. The sensor borrowed 0029, which owns PR age: wrong owner, and the sensor coverage count (#1976) counted 0029 as covered by a sensor that does not watch PR age.

## Fix
New kind `session_overrun` (owner runner, runbook diagnose-only: a restart may kill real work) and this RCA. The sensor raises rca.0033. Signal and expectation in tests/pain/rca-signals.json are written by hand (lesson 1911).
