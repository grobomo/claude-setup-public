# RCA: the manager got gsu-fail items the approval queue had already handled (#4781)
<!-- Index: RCA: redundant gsu-fail items || fixed in #4781, part of #4347 -->

Part of #4347 and #1728. Planner draft dl-a07934e2.

## Symptom
Item 9366 (run 20261230-132131) told the manager to write the next round's sudo plan. The queue had restaged sudo-plans/450-approval-queue.md at 13:44 CST with #3998 #3646 #1970 #3382, so the manager could only close it. Items 7515 and 7761 closed the same way.

## 5 whys
1. Why an item? watch-gsu-runs always queued a gsu-fail item for a failed run.
2. Why always? It was written before the approval queue (#450) restaged failed cards by itself.
3. Why not noticed? Nothing compared the failed cards with the next plan.

## Fix
watch-gsu-runs reads the restaged plan (GSU_PLANS_DIR, file 450-approval-queue.md). When every failed card is a "## #N" section there, no item is queued; the card notes from close_covered still go out. One failed card missing from the plan still gives an item.

The failed run also posts one short note on the first failed card (the approval issue), once per run (mark RUN+restaged).

Proof signal: 0 gsu-fail items in 7 days when the restaged plan covers the failed cards.
