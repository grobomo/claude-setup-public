# RCA: A card whose PR shares no file with its After: PRs stayed held unti...
<!-- Index: RCA: A card whose PR shares no file with its After: PRs stayed held unti... || #4582 -->

## Symptom
A card whose PR shares no file with its After: PRs stayed held until those PRs ended

## Timeline
Planner-written After: lines (#1336) block a Queued card until every named PR ends. The rule never looked at what the PRs touch, so a card whose own PR is disjoint still waited (planner draft dl-7174704d, card #4582).

## Cause chain (5 whys)
1. Card waited on unrelated PRs. 2. unblock-cards lifts only when all refs are done. 3. After: was meant to prevent merge conflicts. 4. Done-ness was the only available proxy for no conflict. 5. Nobody compared file lists.

## Why tests missed it
tests/test_unblock_cards.sh covered only done/open state, never file overlap.

## Why nobody noticed sooner (missing alarm?)
A held card looks like a normal wait; no signal compares hold age with real conflict risk.

## Fix
tools/unblock-cards lifts an After: hold when the card's own open PR shares no file (shared index pages ignored) with the open After: PRs. Doubt keeps the hold: no own PR, unreadable list, 100+ files, open card blocker.

## Prevention
Tests L1-L9 in tests/test_unblock_cards.sh; a mutation that skips the compare fails L2.
