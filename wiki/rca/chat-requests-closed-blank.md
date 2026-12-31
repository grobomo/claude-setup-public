# RCA: chat requests closed done with a blank note (#4416)
<!-- Index: RCA: chat requests closed blank || #4416, dl-02358a75, part of #1728 -->
Topics: comms-app testing

## Symptom
The user (chat, 2026-12-30): "your requests closing without an answer". In 7 days 77 of 102 chat items closed done had an empty note; all 92 deferred items had text (defer already needs a reason). Items 9304 and 9305 (routes.db asks) closed done with note '' : the comms app showed a bare "closed", and the flip they asked for never got a card. Numbers: card #4416 (planner draft dl-02358a75).

## Cause chain (5 whys)
1. Why did the user see "closed" and nothing else? The item's note was empty, and the app shows the note.
2. Why was the note empty? The manager ran `secretary done ID` with no text.
3. Why did it do that? close() in tools/secretary allowed a blank done on a chat item, and the #3393 refusal (done with text on a local chat item) told it, word for word, "then close it with: secretary done ID": the blank close.
4. Why did #3393 ask for a blank close? It guarded a different harm (a reply typed into done that posts nothing), so it pushed the reply to `secretary say` and saw the note as unused.
5. Why did nothing catch 77 blank closes? No rule said a chat close needs a result, no test asserted it, and no sensor counts blank closes. dl-45830e01 fixed the relay wording, not the note.

## Why the system let it happen
A refusal hint is a command the manager copies. The hint was tested for its wording (#9, say), not for what it leaves behind in the DB.

## Fix (this PR)
close() refuses `done` on a local chat item unless the note names where the result is: `#N`, `card #N` or a `dl-` key (8 hex). The hint now names that form: `secretary done ID "answered on #N"`. Tests: tests/test_secretary_chat_close_result.py, CD1/CD3 in tests/test_secretary.sh.

Options weighed: (a) a hook on the manager's Bash calls: misses other callers; (b) a check in close(): every path goes through it, chosen; (c) a free-text minimum length: "ok ok ok" passes and says nothing. Defer is left alone: it already needs a reason and all 92 had one.

## Follow-ups (not in this PR)
- The comms app shows the note (the #N link) instead of a bare "closed" (modules/comms-app/serve-comms-app.py, also changed by the dl-74404fc6 card).
- A daily sensor that counts blank chat closes and files a card if any appear.
