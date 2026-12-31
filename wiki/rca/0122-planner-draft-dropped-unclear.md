# RCA: a planner draft refused twice by the claim gate was dropped whole (#4551)
<!-- Index: RCA: planner draft dropped whole after two refusals || fixed in #4551, part of #1728 -->
Topics: workers testing

Found: 2026-12-31, planner draft dl-a5c3e91c. Part of #1728.

## Symptom
- 4 of the last 8 planner ticks (22:11 to 23:24 CST) ended "refused", each after 816 to 994 s of drafting. 2 free workers got 0 startable P0 cards (LOW-SUPPLY, item 9058).
- One dropped draft was dl-301d19df, the delegate meant to pre-check these quotes.
- The refused lines were prose claims ("evidence says unclear"), not PATH:LINE quotes.

## 5 whys
1. No cards were posted: the tick returned result "refused".
2. The gate refused the reworded draft too. The reviser only drops lines, and a draft with one such claim in a single-item post cannot be fixed by dropping an item.
3. The code after the second refusal had only one way out: record "refused" and drop the draft (start-planner-run, "refused twice").
4. The first cut (drop_quoted) ran only when the reviser printed nothing, not when the reviser's output was refused again.
5. No test covered "refused twice, the quoted line is still there".

## Fix (#4551)
After the second refusal, cut the sentences the gate quoted (drop_quoted, nothing added) and check the rest once more. Still refused: result "refused" as before. Test: tests/runner/test_planner_refused_recheck.py (gate runs 3 times, post holds the rest). A mutant that skips the cut fails it.

## Follow-up
File dl-301d19df as its own delegate (the quote pre-check) so refusals are rarer.
