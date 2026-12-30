# RCA: the receptionist could not edit or cancel a routed request (#4248)
<!-- Index: RCA: receptionist cannot edit or cancel routed requests || #4248, part of #1728 -->
Topics: comms-app

## Symptom
At 15:36 CST the user wrote: "Now those two requests look like duplicates. You need a better way to edit your requests or cancel old ones. This is frustrating." The receptionist had answered: "I can't edit or cancel requests I've already routed". Two near-identical items sat waiting for the secretary.

## Cause chain (5 whys)
1. The duplicate stayed. Why: the receptionist could not change or withdraw an item.
2. Why: its only reply line was ROUTE, which always adds an item. Nothing in the server touched an existing one.
3. Why the prompt said "I can't": that was true, and the prompt did not offer a way out.
4. Why nobody saw it: tests covered sending (#4240, #4243), never correcting a send. A corrected request was treated as a new one.
5. Why the design allowed it: the chat to item link (chat-watch.json) was built only for progress relay (#80), not for control.

## Fix
EDIT: item-N and CANCEL: item-N reply lines (modules/comms-app/edit_cancel.py). They act only on an item listed for this chat in chat-watch.json whose status is waiting; the UPDATE itself tests waiting, so a race with the manager cannot overwrite a taken item. Refusals (given, closed, other chat, unknown, empty edit) are plain reply lines. Test: modules/comms-app/tests/test_edit_cancel_routed.py.

## Left open
Requests sent through the hub path (not add-local) are not secretary items yet, so EDIT/CANCEL refuse them as "not routed from this chat". Next step: a hub-side edit.
