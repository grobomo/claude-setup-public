# RCA 0144: the receptionist took a quoted update as its own message
<!-- Index: RCA 0144: quoted update taken as own || #4524, part of #1728 -->

## Symptom
At 18:00:51 CST on 2026-12-30 the user quoted an update (`> [update, claude, 17:57 CST] ...`) and asked to stop explaining who the planner is. The receptionist answered "Got it, I'll leave out who the planner is" and drafted a request to change its own standing instructions. A repeat of #4155 (fix c0309f1a3, RCA 0057 option G), one day after that fix.

## Timeline
- 2026-12-29: #4155 adds the author tag to reply quotes and one prompt sentence (QUOTE_RULE in modules/comms-app/ask_rules.py).
- 2026-12-30 18:00:51 CST: the quote carried `[update, claude, ...]`, so the tag worked; the answer still took the blame.
- 2026-12-30 18:05:35 CST: the user corrected it; card #4524.

## Cause chain (5 whys)
1. Why did it promise to change its own replies? The model read "stop doing X" as a request to itself; the prompt rule only covered questions ("answer about what its author claimed", "do not apologize"), not change requests.
2. Why was a change request not covered? #4155 was framed as "a question about a quoted message"; the 18:00 message was an instruction, a case nobody wrote down.
3. Why did nothing catch it after the model answered? The rule was prompt only: no code looked at the answer. A long prompt (about 9000 chars) is advice the model may weigh down.
4. Why did the #4155 test pass? test_reply_quote_author.py checks the tag text and that the rule string is in the prompt, never what the model does with a quoted message.
5. Why was a prompt-only rule accepted as the fix? The repo has a working pattern for this (route_tags.promise_unsent + PROMISE_ASK, #4240: a code check on the answer plus one retry), but the #4155 review did not ask for a behavior check, and the rules page marks the line "(prompt only)" without a follow-up.

## Why the system let it happen
No rule says a model rule needs a code check on the output when one is possible (global rule 3 "Enforce principles" exists but the review did not apply it to prompt rules).

## Fix (#4524)
- Prompt: a change request on a quoted message goes to that message's author (an update -> the update writer, modules/comms-app/relay_line.py; a worker -> that worker), never to the receptionist's own replies.
- Code: modules/comms-app/quote_target.py reads the quote author; when it is not the receptionist and the answer takes the change on itself ("I'll leave out", "my standing instructions", a Title naming the receptionist), the server runs one retry turn (QUOTE_ASK) and uses that answer; a second miss is logged.
- Test: modules/comms-app/tests/test_quote_target.py replays the 18:00:51 chat (update quote -> flagged) and a quoted receptionist message (not flagged); a mutant that drops the author check fails it.

## Options considered
- Prompt only, reworded: same failure mode as #4155; rejected.
- Deterministic check + one retry (chosen): same shape as #4240, cheap (one extra turn only on a hit).
- Rewrite the answer in code: brittle, would put words in the model's mouth; rejected.
