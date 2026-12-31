<!-- Index: RCA 0164: split runs filed no cards after the report schema (#4681) -->
# RCA 0164: split runs filed no cards after the report schema (#4681)

Topics: workers testing

## Symptom
From about 14:35 CST on 2026-12-31 every P0 split run ended "split #1728 claudeN: no usable JSON block (IndexError); no cards" (6 runs, per the card #4681). Free workers had nothing to start (LOW-SUPPLY alarm, fleet 45% busy for 3 h).

## Cause chain (5 whys)
1. Why no cards? `split_make` in tools/route-cards-to-workers found no ```json fence in the run's last message.
2. Why no fence? The run's result was the structured report, not the free-text last message the split prompt asks for.
3. Why a report? #4519 made `run_script` in tools/route-start add `--json-schema HANDOFF_SCHEMA` to every run, split runs included.
4. Why every run? `run_script` had no notion of run kind; the change assumed all runs end the same way, but split runs have their own output contract (a cards JSON block).
5. Why not caught? The #4519 test only checked that the flag is present; the split tests feed a hand-written .out and never look at the command a split run starts with. No stub claude honored --json-schema.

## Why nothing alarmed
No signal counts "split ran N times, 0 cards"; the no-JSON line is only a log line.

## Fix
`run_script(..., schema=False)` for keys `split-N` (launch()). Test: tests/test_route_start_split_no_schema.sh (fails on main). Peer-verify runs end with a "PEER-VERIFY:" line, but no tool parses it, so they keep the report.

## Follow-ups (not in this PR)
- Pain signal when 3 split runs in a row file 0 cards.
