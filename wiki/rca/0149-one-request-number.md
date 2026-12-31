# RCA: only one request number, in the receptionist's words (#4495)
<!-- Index: RCA: one request number, shown as the receptionist's words || #4495, part of #1728 -->
Topics: comms-app

## Symptom
A reply that routed three requests ended "I sent it as request item 9603." Two numbers were lost, and the line read as the receptionist's own words although the server wrote it. The receptionist's first answer also guessed a number before any request existed.

## Cause chain (5 whys)
1. Only the last id showed. Why: `ROUTE_QUEUED` held one slot, `{"id": ""}`; each `route_chat` call overwrote it.
2. Why one slot: it was added in #3880 for a reply with one ROUTE line. #4240/#4243 later let a reply carry several, and queued them in a loop, but nobody revisited what the loop did to the slot.
3. Why it looked like the receptionist's words: the server appended a sentence to the answer text, the same field the model wrote.
4. Why the first answer guessed: the number exists only after queuing, which happens after the answer is written. The prompt told the model to report the id, so it filled the gap from memory.
5. Why no test caught it: the #3880 test uses one ROUTE line, so "last id" and "all ids" gave the same result.

## Why the system let it happen
A slot that is right for N=1 passes every test written for N=1. The multi-route change (#4240) had no check that listed every consumer of per-route state.

## Fix
- `ROUTE_QUEUED["ids"]` is a list; every queued id is kept in order (edits and cancels are added to the same update text).
- The ids are posted as one server update in the chat ("Sent as requests item 9601, item 9602 and item 9603"), styled like the secretary's updates, and are not in the reply.
- The prompt now points the receptionist at that update (and recent.md) for the number.
- `modules/comms-app/tests/test_request_ids_update.py`: three routes, one route, a refused route; mutation (keep only the last id) fails it. A 390x844 screenshot is in wiki/ux-walks/s/4495-request-ids-update.png.
