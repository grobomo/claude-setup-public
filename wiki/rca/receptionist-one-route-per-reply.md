# RCA: the receptionist queued one request per reply (#4240)
<!-- Index: RCA: receptionist one ROUTE per reply || #4240, part of #1728 -->
Topics: comms-app

## Symptom
At 15:31 the receptionist said "I can only send one request per reply" and promised the second for the next reply. It never sent it; the case went out only when the user asked again.

## Cause chain (5 whys)
1. The second request was never queued. Why: the server queues one thing per reply.
2. Why: it read all ROUTE lines but used only the last (`tags[-1]`), and the prompt said "End your answer with one last line".
3. Why the prompt said so: it was written for the single-request case (#80); nobody revisited it when users began sending two asks in one message.
4. Why the promise was never kept: a promise in prose is not a state. Nothing remembered it, so the next reply had no reason to send it.
5. Why nothing caught it: no test covered 2 ROUTE lines, and no check compared a reply's words with its ROUTE lines.

## Fix
- `modules/comms-app/route_tags.py`: parse every ROUTE line; the server queues each one.
- Prompt: one ROUTE line per request, each after its own Title/Details/Priority; never promise a later send.
- Promise filter: a reply with promise words ("next reply", "I will send ... later") and no ROUTE line gets one retry turn that asks for the ROUTE now.
- Test: tests/test_comms_app_multi_route.py (a mutant back to the last tag only fails it).

## Open
A promise with a ROUTE line for only one of two requests is not caught (the words cannot tell). The prompt rule covers it.
