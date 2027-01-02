# RCA: the auto reviewer refused its own output on every try (#4785)
<!-- Index: RCA: reviewer refusal loop || fixed in #4785, part of #1728 -->
Topics: board-and-github testing

Part of #1728. Card #4658, PR 4164 waited 127 min.

## Symptom
tools/review-worker-pr exited 3 twice (21:21Z, 21:30Z) on PR 4164 head 3433911: "secret or home-path shape". The router logged "gave up ... review by hand" each pass, though decision 0302 says no hand review.

## 5 whys
1. Why no review? A fix quoted a line the SECRET regex matches (token=, /home/).
2. Why did the retry fail? The #588 retry runs the same input; the same model quotes the same line. Only the "fix is not a string" refusal had a second ask.
3. Why "by hand"? The router's give-up text assumed rc 3 is rare and a human reads it.
4. Why unseen? The raw output was dropped, so nobody saw which fix tripped.
5. Why no signal? A refusal is logged (refusals.jsonl) but a same-cause repeat is not counted as a loop.

## Options (rule 7)
Not researched with Reddit: no access, asked via broker in the PR. Known pattern (model-API docs, validate-and-reprompt): feed the validation error back once, then fall back deterministically.
- A: retry with the reason only: the model may repeat it.
- B: redact the span and save: turns a refusal into a pass and keeps the raw text on disk; the self-change review refused it (rules 1, 3).
- C (chosen): ask again with the reason; still refused -> exit 3, reason in the .refused file. No redaction, no raw file.

## Fix
review-worker-pr: one generic re-ask with the refusal reason (secret, path, link, non-ASCII, structure). Still refused -> exit 3 as before. The router text no longer says "by hand"; it points to the .refused file.
Open: a repeat rc 3 is still unrouted to a worker; follow-up.
