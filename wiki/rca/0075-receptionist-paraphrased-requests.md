# RCA 0075: receptionist wrote routed requests from memory
<!-- Index: RCA 0075: paraphrased routed requests || the receptionist rewrote the user's asks and merged two (#4217, #1728) -->

## Symptom
On 2026-12-29 the user said: "Always use my exact words when possible in requests from now on" and "Read my actual messages where I requested things, don't guess from memory". Two cases: a routed request carried the receptionist's paraphrase, not the user's words; and a separate ask (15:33) was folded into another case.

## 5 whys
1. Why a paraphrase? The ROUTE prompt asks for a request text and nothing says it must be the user's words.
2. Why did that text come from memory? The model writes it from the chat summary it holds, not by copying from the turn that made the ask.
3. Why was a second ask folded in? The ROUTE format allows one request per answer, so two asks in one turn became one summary.
4. Why was it not refused? No code compares the request with what the user typed; any text is accepted.
5. Why did nothing catch it? Tests checked that a route happens, never what the routed text says; the user is the only one who reads both.

## Fix
modules/comms-app/route_quote.py (#4217): check_quote accepts a quote only as a substring of a user turn; choose_requests falls back to the retry, then to the newest user message verbatim, and gives one request per "ROUTE: new" line. Wiring it into the prompt and parser is a follow-up after #4212 merges (that PR changes serve-comms-app.py).

## Open
Quotes are checked, not the split itself: a model that merges two asks into one valid quote still passes.
