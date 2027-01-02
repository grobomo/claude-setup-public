# RCA: a delegate naming a P0 card by number sat in the rest band (#4835)
<!-- Index: RCA: P0 key named by number || fixed in #4835, part of #1728 -->

Found: planner draft dl-a5aaf3b3. Part of #1728.

## Symptom
dl-3924fc08 ("PR 4199 (#4693)") sat 2 h in the rest band. P0_FACT in collect-planner-feeds matched only "p0-of-N" or "P0 card #N", and the text had neither.

## 5 whys
1. Why in the rest band? supply_key found no word or P0_FACT match.
2. Why no match? The delegate author named the card by number only.
3. Why does a text rule decide? dl-4a66fb44 (decision 0326) added P0_FACT as a cheap stand-in for the card's fact, with the text as the only input (src_delegate sees no cards).
4. Why not the label? src_cards ran earlier but kept nothing from labels for later sources.
5. Why did nothing catch it? No test used a number-only text.

## Fix
src_cards records every card with a p0-of-* label (P0_CARDS). supply_key also returns true when the text holds #N or "PR N" for a number in that set. The label is the fact; the text is only a pointer. Test: tests/runner/test_collect_planner_feeds_p0_number.py.

Limit: a PR number that equals no card is ignored; a PR number equal to a P0 card number would match (numbers share one space on GitHub, so this cannot clash).

## System that prevents it
Enforced by: tests/runner/test_collect_planner_feeds_p0_number.py
Proof signal: delegate keys naming a p0-of-* card by number found in the rest band of a planner feed, target 0 per day
Check: manual no command measures this signal yet, a person reads it
