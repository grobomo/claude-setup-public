# RCA: Planner drop loses the gate's reason (#4588)
<!-- Index: RCA: Planner drop loses the gate's reason || #4588 -->

## Symptom
The planner drops an item the claim gate refused and the tick row keeps only the key, so the manager cannot read the gate's reason

## Timeline
- #3395: the planner learns to drop only the refused item and post the rest.
- #4588 (draft dl-a502333e, part of #1728): the manager cannot tell from the session facts why a delegate key was dropped.

1. The manager sees a key missing from the planner's post.
2. The tick row lists only the posted keys; the drop is a line in `why` ("dropped refused KEY").
3. The gate's reason lines were used to pick the item (`refused_items`) and then discarded.
4. The drop code had one job: choose the item to cut, not record why.
5. No reader of the row needed the reason until the manager had to fix a delegate key.

## Why tests missed it
Tests checked which item was dropped and that the rest posted, never what the row kept about the refusal.

## Why nobody noticed sooner (missing alarm?)
A drop is a normal, handled path: the tick result is `posted`, so no alarm fires. The loss is only felt when someone wants to fix the key.

## Fix
`start-planner-run` keeps a map dropped key -> gate reason lines (at most 3 lines of 300 characters) at both drop places and `log_row` writes it as the `refused` field when not empty. `planner-facts.py` adds the refused keys of the newest tick row, each with its first reason cut to 120 characters, to the Planner 24h line. Tests: tests/runner/test_planner_refused_reason.py and test_planner_facts.sh.

## Prevention
The tick row is the one record of a tick: a new drop path must put its reason in `refused` too. The new test fails when the field is not written.
