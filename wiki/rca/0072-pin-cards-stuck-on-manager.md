# RCA 0072: pin cards sat on the manager label for 30 h
<!-- Index: RCA 0072: pin cards stuck on manager || nothing showed unlabelled pin cards (#4210, #1728) -->

## Symptom
Pin-of-1199 cards #3771 and #3772 were unlabelled to `manager` after "failure 2 of 2" and waited about 30 h. Worker claude6 sat idle "pinned to #1199" the whole time.

## 5 whys
1. Why idle? The only work pinned to it was on the two cards, which no worker may take while labelled manager.
2. Why did nobody relabel? Nothing showed the cards: "Manager steps waiting" counts only titles "Manager step from PR".
3. Why not shown elsewhere? Session facts had no block for pin cards; the unlabel path was built without a display.
4. Why 30 h? A manager card with no display has no clock; the oldest-wait line reads another source.
5. Why did nothing catch it? No check compares "idle worker" with "its pinned cards wait on the manager".

## Why the system let it happen
A state the router creates (unlabel to manager) had no matching glanceable view.

## Fix (#4210)
- show-session-facts.sh lists each open card with labels pin-of-N and manager, first among the idle-worker blocks, with `tools/route-act relabel N`.
- tests/test_session_facts_pin_manager.sh covers it; a mutation dropping the label filter fails it.

## Not done
The verdict "why" text and an automatic relabel after 1 h in tools/route-cards-to-workers: a later card (that file is edited by another card).

- Update 2026-12-30 (#4273): the relabel hint names only an assign card in Queued or Now; a Queued card with a refused DONE ALREADY row shows "done claim refused: board verify N" instead.
