# RCA: Retiring a delegate key left its open planner card live, so a worke...
<!-- Index: RCA: Retiring a delegate key left its open planner card live, so a worke... || #4626 -->

## Symptom
Retiring a delegate key left its open planner card live, so a worker started a job that was given up

## Timeline
- A planner job is noted with `delegate TEXT`; the planner files a card titled "KEY: ..." (tools/board plan_key_title, #3472).
- `delegate --done KEY` only appended a done row, so the feed dropped the key (#3581).
- The card stayed open; a worker could start it later (#1728, card #4626).

## Cause chain (5 whys)
1. Why did a worker start a given-up job? Its card was still open.
2. Why open? `delegate --done` touched only delegate.jsonl.
3. Why only that? The card was built as a feed (key list), and the card side was never connected to retiring.
4. Why not connected? tools/board drop (#4109) came later and no step linked the two.
5. Why unseen? No check compares done keys with open cards titled "KEY:".

## Why tests missed it
tests/test_delegate.sh checked the row only, never an open card.

## Why nobody noticed sooner (missing alarm?)
A started worker looks normal; only the planner knows the job was given up.

## Fix
`delegate --done KEY --why TEXT` finds the open card titled "KEY:" and runs `board drop N "retired: TEXT"` (one close path, board keeps its refusal rules: person comment, person-filed, open PR). One line per outcome. Without --why nothing changes. tests/test_delegate_done_card.sh.

## Prevention
Planner callers pass --why when retiring a key. Not done here: a sweep that drops open "KEY:" cards of done keys. The card-find read is a gh title search (fresh, one call); the board snapshot file was not compared (no gh access in the worker run).
