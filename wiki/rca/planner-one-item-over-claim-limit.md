# RCA: one item over the 15-claim limit ended a tick with no cards (#4263)
<!-- Index: RCA: planner one item over the claim limit || #4263, part of #4250 -->
Topics: workers

## Symptom
After #4250, drafts of #1199 items were split to one item per part and each part was refused: "20 claims, the limit is 15" (04:38) and "17 claims, the limit is 15" (05:02). 0 startable cards for 2 free workers.

## Cause chain (5 whys)
1. The tick posted nothing: post_parts gave up on a one-item part (`part of 1 not posted`).
2. A single item held more than 15 claims: Problem, Found, Approach and Acceptance each state several checkable facts.
3. The gate (tools/check-claims, MAX_CLAIMS 15) counts claims over the whole post, and halving stops at one item.
4. The draft prompt never told the model the per-item budget.
5. #4250 handled many items, not the floor case; no test had a single item over the limit.

## Fix
- The draft prompt asks for under 12 claims per item (ITEM_CLAIMS).
- A one-item part over the limit drops unquoted sentences (last first, first sentence of each field and quoted repo lines kept), up to 3 tries; the gate limit is not raised.
- A part that still cannot fit says so in the tick row ("cannot fit the claim limit").
