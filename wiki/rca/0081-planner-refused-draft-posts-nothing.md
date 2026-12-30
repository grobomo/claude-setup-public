# RCA: a refused planner draft posted nothing (#4250)
<!-- Index: RCA: planner refused draft posted nothing || #4250, part of #1728 -->
Topics: wiki-and-docs

## Symptom
From 2026-12-29 00:09, 6 planner ticks ended "revise printed nothing" and 3 were refused on "23 claims, the limit is 15". No post since 01:37 the next day; 3 workers stood by.

## Cause chain (5 whys)
1. No cards posted. Why: both refusals ended the tick with no post.
2. "Printed nothing": the reviser's text went through `only_drops` (#3744), which keeps only whole draft lines or sentence subsets. A reviser that reflows or adds markdown leaves no kept line, and `revise` raised.
3. Claim count: the gate counts claims over the whole post. A post of up to 10 items can pass 15 claims, and the reviser was asked to drop sentences no reason names.
4. Why it stayed broken: the raw reviser output was not kept, so the exact reflow could not be checked (cause 2 is the code path, not proven from output).
5. Why nothing caught it: tests covered a reviser that drops, never one that reflows, and no test had an over-limit draft.

## Fix
- `revise` keeps the raw output in `planner-revise-raw.txt`. Empty after `only_drops` raises `NothingKept`; the tick then drops the sentences holding the quoted parts of the reasons (no model call) and posts the rest. If no quote is found, nothing is posted and the tick says so.
- A "N claims, the limit is M" refusal posts the items in halves until each part passes (`post_parts`).
- Test: tests/test_planner_partial_post.sh.
